import 'package:flutter_test/flutter_test.dart';

import 'package:cenato/data/finto/agenda_repository_finto.dart';
import 'package:cenato/data/finto/dipendenze_finte.dart';
import 'package:cenato/domain/modelli/notifica.dart';
import 'package:cenato/domain/modelli/paziente.dart';
import 'package:cenato/domain/modelli/profilo.dart';
import 'package:cenato/domain/modelli/visita.dart';
import 'package:cenato/domain/regole/fuso_agenda.dart';
import 'package:cenato/domain/repository/pazienti_repository.dart';

/// Regole dell'agenda sul repository finto, le stesse della migrazione 015
/// (provate in SQL da supabase/tests/agenda.sql): UC_GV_1-UC_GV_4, RF_GV_1-9,
/// RF_GN_5, RNF_A_6, SCD_2.
void main() {
  // Lunedì 14 dicembre 2026, 09:00 a Roma. Marco (p1) è il paziente simulato.
  final adesso = DateTime.utc(2026, 12, 14, 8);
  final lunedi = DateTime(2026, 12, 21); // la settimana dopo

  late DipendenzeFinte finte;
  late AgendaRepositoryFinto agenda;

  DateTime alle(DateTime giorno, int ora, int minuto) =>
      istanteRoma(giorno.year, giorno.month, giorno.day, ora, minuto)!;

  Future<void> catturaErrore(
    Future<void> Function() f,
    String codice,
  ) async {
    try {
      await f();
      fail('Doveva fallire con $codice');
    } on ErroreOperazione catch (e) {
      expect(e.codice, codice, reason: e.messaggio);
    }
  }

  setUp(() {
    finte = DipendenzeFinte();
    agenda = finte.agenda..adesso = () => adesso;
    finte.notifiche.adesso = () => adesso;
    // Lunedì 14-19 e martedì 9-13 con visite da 45 minuti (SC_GV_3).
    agenda.impostaDisponibilita(
      const DisponibilitaSettimanale(
        durataMin: 45,
        fasce: [
          FasciaOraria(giorno: 1, inizioMin: 14 * 60, fineMin: 19 * 60),
          FasciaOraria(giorno: 2, inizioMin: 9 * 60, fineMin: 13 * 60),
        ],
      ),
    );
    // Finestra di Marco aperta oggi e per due settimane.
    agenda.impostaFinestra(
      'p1',
      FinestraPrenotazione.date(DateTime(2026, 12, 14), DateTime(2026, 12, 28)),
    );
  });

  List<Notifica> avvisiPer(Ruolo r, TipoNotifica t) => [
    for (final n in finte.notifiche.tutte(r))
      if (n.tipo == t) n,
  ];

  group('disponibilità (UC_GV_3)', () {
    test('salva e rilegge giorni, fasce e durata', () async {
      await agenda.salvaDisponibilita(
        const DisponibilitaSettimanale(
          durataMin: 30,
          fasce: [FasciaOraria(giorno: 3, inizioMin: 540, fineMin: 720)],
        ),
      );
      final d = await agenda.disponibilita();
      expect(d.durataMin, 30);
      expect(d.fasce, hasLength(1));
    });

    test('fasce sovrapposte o con fine prima dell\'inizio: CN014', () async {
      await catturaErrore(
        () => agenda.salvaDisponibilita(
          const DisponibilitaSettimanale(
            fasce: [
              FasciaOraria(giorno: 1, inizioMin: 600, fineMin: 720),
              FasciaOraria(giorno: 1, inizioMin: 700, fineMin: 800),
            ],
          ),
        ),
        'CN014',
      );
      await catturaErrore(
        () => agenda.salvaDisponibilita(
          const DisponibilitaSettimanale(
            fasce: [FasciaOraria(giorno: 1, inizioMin: 800, fineMin: 700)],
          ),
        ),
        'CN014',
      );
    });

    test('modificare la disponibilità non sposta le visite già fissate', () async {
      final v = await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await agenda.salvaDisponibilita(const DisponibilitaSettimanale());
      final dopo = await agenda.visitePaziente('p1');
      expect(dopo.single.id, v.id);
      expect(dopo.single.inizio, alle(lunedi, 14, 0));
    });
  });

  group('fissare, spostare, annullare (UC_GV_1, RF_GV_4)', () {
    test('fissa una visita: il paziente è avvisato e la scheda si aggiorna', () async {
      final v = await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      expect(v.stato, StatoVisita.fissata);
      expect(v.origine, OrigineVisita.nutrizionista);
      expect(finte.dati.prossimeVisite['p1'], alle(lunedi, 14, 0));
      final avvisi = avvisiPer(Ruolo.paziente, TipoNotifica.visitaFissata);
      expect(avvisi, hasLength(1));
      expect(avvisi.single.titolo, contains('21/12 alle 14:00'));
      expect(avvisiPer(Ruolo.nutrizionista, TipoNotifica.visitaFissata), isEmpty);
    });

    test('data nel passato: CN005 (flusso 5.2)', () async {
      await catturaErrore(
        () => agenda.fissa(
          pazienteId: 'p1',
          inizio: adesso.subtract(const Duration(hours: 2)),
        ),
        'CN005',
      );
    });

    test('stesso slot di un\'altra visita: CN003 (RNF_A_6)', () async {
      await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await catturaErrore(
        () => agenda.fissa(pazienteId: 'p2', inizio: alle(lunedi, 14, 0)),
        'CN003',
      );
      await catturaErrore(
        () => agenda.fissa(pazienteId: 'p2', inizio: alle(lunedi, 14, 30)),
        'CN003',
      );
    });

    test('una sola visita futura per paziente: CN004', () async {
      await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await catturaErrore(
        () => agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 16, 15)),
        'CN004',
      );
    });

    test('un paziente archiviato non riceve visite (CN007)', () async {
      await catturaErrore(
        () => agenda.fissa(pazienteId: 'p4', inizio: alle(lunedi, 14, 0)),
        'CN007',
      );
    });

    test('fuori disponibilità: consentito al nutrizionista (eccezione esplicita)', () async {
      final v = await agenda.fissa(
        pazienteId: 'p1',
        inizio: alle(DateTime(2026, 12, 23), 20, 0), // mercoledì sera
      );
      expect(v.stato, StatoVisita.fissata);
    });

    test('sposta: avviso al paziente, stesso slot di un\'altra visita impedito', () async {
      final v = await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await agenda.fissa(pazienteId: 'p2', inizio: alle(lunedi, 16, 15));
      await catturaErrore(() => agenda.sposta(v.id, alle(lunedi, 16, 15)), 'CN003');
      await agenda.sposta(v.id, alle(lunedi, 14, 45));
      expect(finte.dati.prossimeVisite['p1'], alle(lunedi, 14, 45));
      expect(avvisiPer(Ruolo.paziente, TipoNotifica.visitaSpostata), hasLength(1));
    });

    test('sposta nel passato: CN005', () async {
      final v = await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await catturaErrore(
        () => agenda.sposta(v.id, adesso.subtract(const Duration(days: 1))),
        'CN005',
      );
    });

    test('annulla: lo slot torna libero e il paziente è avvisato', () async {
      final v = await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await agenda.annulla(v.id);
      expect(finte.dati.prossimeVisite['p1'], isNull);
      expect(avvisiPer(Ruolo.paziente, TipoNotifica.visitaAnnullata), hasLength(1));
      // Ora un altro paziente può occupare lo slot.
      await agenda.fissa(pazienteId: 'p2', inizio: alle(lunedi, 14, 0));
    });

    test('una visita annullata non si modifica più (SCD_2): CN007', () async {
      final v = await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await agenda.annulla(v.id);
      await catturaErrore(() => agenda.sposta(v.id, alle(lunedi, 15, 30)), 'CN007');
      await catturaErrore(() => agenda.annulla(v.id), 'CN007');
    });

    test('una Prenotata spostata dal nutrizionista diventa Fissata', () async {
      final p = await _prenotaComePaziente(finte, agenda, alle(lunedi, 14, 0));
      await agenda.sposta(p.id, alle(lunedi, 15, 30));
      final v = (await agenda.visitePaziente('p1')).single;
      expect(v.stato, StatoVisita.fissata);
    });

    test('segna svolta: solo una visita già iniziata', () async {
      final futura = await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await catturaErrore(() => agenda.segnaSvolta(futura.id), 'CN007');
      final passata = agenda.precarica(
        pazienteId: 'p2',
        inizio: adesso.subtract(const Duration(hours: 1)),
      );
      await agenda.segnaSvolta(passata.id);
      expect(
        (await agenda.visitePaziente('p2')).single.stato,
        StatoVisita.svolta,
      );
      expect(finte.dati.ultimeVisite['p2'], isNotNull);
    });

    test('le visite finite diventano Svolte da sole', () async {
      agenda.precarica(
        pazienteId: 'p2',
        inizio: adesso.subtract(const Duration(hours: 5)),
      );
      expect(await agenda.segnaVisiteSvolte(), 1);
      expect(await agenda.segnaVisiteSvolte(), 0);
    });
  });

  group('calendario (UC_GV_2, RF_GV_2)', () {
    test('visite del periodo, filtrate per paziente', () async {
      await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await agenda.fissa(pazienteId: 'p2', inizio: alle(lunedi, 16, 15));
      await agenda.fissa(
        pazienteId: 'p3',
        inizio: alle(DateTime(2026, 12, 29), 9, 0),
      );
      final settimana = await agenda.visite(
        da: DateTime(2026, 12, 21),
        a: DateTime(2026, 12, 27),
      );
      expect(settimana, hasLength(2));
      final solo = await agenda.visite(
        da: DateTime(2026, 12, 21),
        a: DateTime(2026, 12, 27),
        pazienteId: 'p2',
      );
      expect(solo.single.pazienteId, 'p2');
    });
  });

  group('finestra di prenotazione (RF_GV_7)', () {
    test('imposta e rilegge; fine prima dell\'inizio rifiutata', () async {
      final f = FinestraPrenotazione.date(DateTime(2027, 1, 5), DateTime(2027, 1, 19));
      await agenda.salvaFinestra('p2', f);
      expect(await agenda.finestra('p2'), f);
      await catturaErrore(
        () => agenda.salvaFinestra(
          'p2',
          FinestraPrenotazione.date(DateTime(2027, 1, 19), DateTime(2027, 1, 5)),
        ),
        'CN005',
      );
    });

    test('quando si apre il paziente riceve un solo avviso', () async {
      expect(await agenda.avvisiFinestra(), 1);
      expect(await agenda.avvisiFinestra(), 0);
      expect(
        avvisiPer(Ruolo.paziente, TipoNotifica.finestraPrenotazione),
        hasLength(1),
      );
    });

    test('finestra non ancora aperta o visita già presente: nessun avviso', () async {
      agenda.impostaFinestra(
        'p1',
        FinestraPrenotazione.date(DateTime(2027, 1, 5), DateTime(2027, 1, 19)),
      );
      expect(await agenda.avvisiFinestra(), 0);
      agenda.impostaFinestra(
        'p1',
        FinestraPrenotazione.date(DateTime(2026, 12, 14), DateTime(2026, 12, 28)),
      );
      await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      expect(await agenda.avvisiFinestra(), 0);
    });
  });

  group('prenotazione del paziente (UC_GV_4, RF_GV_8, SD_5)', () {
    test('slot libero nella finestra: confermata subito, il nutrizionista è avvisato', () async {
      final v = await agenda.prenota(alle(lunedi, 14, 45));
      expect(v.stato, StatoVisita.prenotata);
      expect(v.origine, OrigineVisita.paziente);
      expect(
        avvisiPer(Ruolo.nutrizionista, TipoNotifica.visitaPrenotata),
        hasLength(1),
      );
      expect(finte.notifiche.visite['p1'], alle(lunedi, 14, 45));
    });

    test('gli intervalli occupati non dicono da chi', () async {
      await agenda.fissa(pazienteId: 'p2', inizio: alle(lunedi, 14, 0));
      final occupati = await agenda.intervalliOccupati(da: lunedi, a: lunedi);
      expect(occupati, [Intervallo(alle(lunedi, 14, 0), alle(lunedi, 14, 45))]);
    });

    test('scontro tra due pazienti: vince il primo, l\'altro riceve CN003', () async {
      agenda.occupatiDaAltri.add(
        Intervallo(alle(lunedi, 15, 30), alle(lunedi, 16, 15)),
      );
      await catturaErrore(() => agenda.prenota(alle(lunedi, 15, 30)), 'CN003');
      // Un altro slot resta prenotabile.
      await agenda.prenota(alle(lunedi, 16, 15));
    });

    test('orario non allineato agli slot o fuori finestra: CN005', () async {
      await catturaErrore(() => agenda.prenota(alle(lunedi, 15, 0)), 'CN005');
      await catturaErrore(
        () => agenda.prenota(alle(DateTime(2027, 1, 4), 14, 0)),
        'CN005',
      );
      await catturaErrore(
        () => agenda.prenota(adesso.subtract(const Duration(hours: 1))),
        'CN005',
      );
    });

    test('una sola visita futura: la seconda prenotazione è rifiutata (CN004)', () async {
      await agenda.prenota(alle(lunedi, 14, 0));
      await catturaErrore(() => agenda.prenota(alle(lunedi, 16, 15)), 'CN004');
    });

    test('senza finestra: CN005', () async {
      agenda.impostaFinestra('p1', null);
      await catturaErrore(() => agenda.prenota(alle(lunedi, 14, 0)), 'CN005');
    });
  });

  group('annullamento e spostamento del paziente (RF_GV_9, SC_GV_4)', () {
    test('oltre 24 ore: annulla, lo slot torna libero e il nutrizionista è avvisato', () async {
      final v = await agenda.prenota(alle(lunedi, 14, 0));
      await agenda.annullaMia(v.id);
      expect(
        avvisiPer(Ruolo.nutrizionista, TipoNotifica.visitaAnnullata),
        hasLength(1),
      );
      expect(await agenda.intervalliOccupati(da: lunedi, a: lunedi), isEmpty);
      // Può prenotare di nuovo (SC_GV_4, passi 5-6).
      await agenda.prenota(alle(lunedi, 14, 45));
    });

    test('sotto le 24 ore: CN006 e la visita resta', () async {
      final v = agenda.precarica(
        pazienteId: 'p1',
        inizio: adesso.add(const Duration(hours: 10)),
        stato: StatoVisita.prenotata,
      );
      await catturaErrore(() => agenda.annullaMia(v.id), 'CN006');
      await catturaErrore(
        () => agenda.spostaMia(v.id, alle(lunedi, 14, 0)),
        'CN006',
      );
      expect((await agenda.mieVisite()).single.stato, StatoVisita.prenotata);
    });

    test('sposta in un altro slot libero; se lo slot è occupato la visita resta', () async {
      final v = await agenda.prenota(alle(lunedi, 14, 0));
      agenda.occupatiDaAltri.add(
        Intervallo(alle(lunedi, 16, 15), alle(lunedi, 17, 0)),
      );
      await catturaErrore(() => agenda.spostaMia(v.id, alle(lunedi, 16, 15)), 'CN003');
      expect((await agenda.mieVisite()).single.inizio, alle(lunedi, 14, 0));
      await agenda.spostaMia(v.id, alle(lunedi, 17, 0));
      final dopo = (await agenda.mieVisite()).single;
      expect(dopo.inizio, alle(lunedi, 17, 0));
      expect(dopo.stato, StatoVisita.prenotata);
      expect(
        avvisiPer(Ruolo.nutrizionista, TipoNotifica.visitaSpostata),
        hasLength(1),
      );
    });

    test('non tocca le visite di altri', () async {
      final altra = agenda.precarica(
        pazienteId: 'p2',
        inizio: alle(lunedi, 16, 15),
        stato: StatoVisita.prenotata,
      );
      await catturaErrore(() => agenda.annullaMia(altra.id), 'CN007');
    });
  });

  group('archiviazione e scollegamento (SCD_2)', () {
    test('archiviare annulla le visite future e non avvisa il paziente', () async {
      await agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0));
      await finte.pazienti.archivia('p1');
      final v = (await agenda.visitePaziente('p1')).single;
      expect(v.stato, StatoVisita.annullata);
      expect(finte.dati.prossimeVisite['p1'], isNull);
      expect(avvisiPer(Ruolo.paziente, TipoNotifica.visitaAnnullata), isEmpty);
    });

    test('il paziente si scollega: visite annullate e nutrizionista avvisato', () async {
      await agenda.prenota(alle(lunedi, 14, 0));
      await finte.pazienti.scollegati();
      expect((await agenda.mieVisite()).single.stato, StatoVisita.annullata);
      expect(
        avvisiPer(Ruolo.nutrizionista, TipoNotifica.visitaAnnullata),
        hasLength(1),
      );
    });
  });

  test('rete assente: ErroreOperazione "rete"', () async {
    agenda.nonRaggiungibile = true;
    await catturaErrore(() async => agenda.disponibilita(), 'rete');
    await catturaErrore(
      () => agenda.fissa(pazienteId: 'p1', inizio: alle(lunedi, 14, 0)),
      'rete',
    );
  });

  test('i pazienti di prova esistono (p1 attivo, p4 archiviato)', () {
    expect(
      finte.dati.pazienti.firstWhere((p) => p.id == 'p4').stato,
      StatoPaziente.archiviato,
    );
  });
}

/// Una visita Prenotata dal paziente simulato (p1).
Future<Visita> _prenotaComePaziente(
  DipendenzeFinte finte,
  AgendaRepositoryFinto agenda,
  DateTime inizio,
) => agenda.prenota(inizio);
