import '../../core/dipendenze.dart';
import '../../domain/modelli/notifica.dart';
import '../../domain/modelli/profilo.dart';
import '../../domain/repository/file_csv.dart';
import '../../domain/repository/promemoria_locali.dart';
import '../dispositivo/file_csv_dispositivo.dart';
import '../alimenti_repository.dart';
import 'agenda_repository_finto.dart';
import 'alimenti_cache_in_memoria.dart';
import 'fonte_alimenti_online_finta.dart';
import 'auth_repository_finto.dart';
import 'check_in_repository_finto.dart';
import 'collegamento_repository_finto.dart';
import 'commenti_repository_finto.dart';
import 'misure_repository_finto.dart';
import 'modelli_repository_finto.dart';
import 'notifiche_finte.dart';
import 'obiettivi_repository_finto.dart';
import 'pazienti_repository_finto.dart';
import 'piani_repository_finto.dart';
import 'profilo_repository_finto.dart';

/// Dipendenze finte (in memoria) per test e per `CENATO_RUOLO_FINTO`.
/// Restituisce anche i singoli oggetti, così i test possono ispezionarli.
class DipendenzeFinte {
  DipendenzeFinte({
    Ruolo? ruolo,
    DatiFinti? dati,
    // Predefinito: le finestre di sistema, così nella demo finta si possono
    // scegliere file veri.
    this.fileCsv = const FileCsvDispositivo(),
  }) : dati = dati ?? DatiFinti(),
       auth = AuthRepositoryFinto(ruoloIniziale: ruolo) {
    pazienti = PazientiRepositoryFinto(this.dati);
    abbonamento = AbbonamentoRepositoryFinto(this.dati);
    collegamento = CollegamentoRepositoryFinto(auth);
    profilo = ProfiloRepositoryFinto(auth);
    obiettivi = ObiettiviRepositoryFinto();
    piani = PianiRepositoryFinto();
    modelli = ModelliRepositoryFinto();
    checkIn = CheckInRepositoryFinto(piani: piani);
    pazienti
      ..checkIn = checkIn
      ..piani = piani;
    misure = MisureRepositoryFinto();
    commenti = CommentiRepositoryFinto(checkIn, dati: this.dati);
    notifiche = NotificheRepositoryFinto(
      ruolo: () => auth.profilo?.ruolo,
      dati: this.dati,
      checkIn: checkIn,
    );
    agenda = AgendaRepositoryFinto(
      dati: this.dati,
      notifiche: notifiche,
      mioPazienteId: () => collegamento.pazienteId,
    );
    // Archiviazione e scollegamento annullano le visite future (SCD_2).
    pazienti.allaArchiviazione = (id) =>
        agenda.annullaFuture(id, dalPaziente: false);
    pazienti.alScollegamento = () {
      agenda.annullaFuture(collegamento.pazienteId, dalPaziente: true);
      auth.scollega();
    };
    // Come i trigger 012 e 014: commento e nuovo piano -> notifica.
    commenti.alNuovoCommento = (_, checkInId) => notifiche.aggiungi(
      Ruolo.paziente,
      TipoNotifica.commento,
      'Nuovo commento dal tuo nutrizionista',
      riferimento: {'check_in_id': checkInId},
    );
    piani.alNuovoPiano = (_) => notifiche.aggiungi(
      Ruolo.paziente,
      TipoNotifica.nuovoPiano,
      'Il tuo nutrizionista ha aggiornato il piano',
    );
    alimenti = AlimentiRepositoryImpl(
      cache: AlimentiCacheInMemoria(),
      online: alimentiOnline,
    );
  }

  final FileCsv fileCsv;
  final DatiFinti dati;
  final AuthRepositoryFinto auth;
  late final PazientiRepositoryFinto pazienti;
  late final AbbonamentoRepositoryFinto abbonamento;
  late final CollegamentoRepositoryFinto collegamento;
  late final ProfiloRepositoryFinto profilo;
  late final ObiettiviRepositoryFinto obiettivi;
  late final PianiRepositoryFinto piani;
  late final ModelliRepositoryFinto modelli;
  late final CheckInRepositoryFinto checkIn;
  late final MisureRepositoryFinto misure;
  late final CommentiRepositoryFinto commenti;
  late final NotificheRepositoryFinto notifiche;
  late final AgendaRepositoryFinto agenda;
  final PromemoriaLocaliFinti promemoria = PromemoriaLocaliFinti();

  /// Con `CENATO_NOTIFICHE_VERE` (main.dart) le notifiche locali vere del
  /// telefono al posto di [promemoria], per provarle con i dati finti.
  PromemoriaLocali? promemoriaVere;
  late final AlimentiRepositoryImpl alimenti;

  /// Servizio online finto: i test ne leggono le chiamate e lo spengono.
  final FonteAlimentiOnlineFinta alimentiOnline = FonteAlimentiOnlineFinta();

  Dipendenze get dip => Dipendenze(
    auth: auth,
    pazienti: pazienti,
    abbonamento: abbonamento,
    collegamento: collegamento,
    profilo: profilo,
    alimenti: alimenti,
    obiettivi: obiettivi,
    piani: piani,
    modelli: modelli,
    checkIn: checkIn,
    misure: misure,
    commenti: commenti,
    notifiche: notifiche,
    promemoria: promemoriaVere ?? promemoria,
    agenda: agenda,
    fileCsv: fileCsv,
  );
}
