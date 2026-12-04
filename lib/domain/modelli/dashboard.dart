import '../regole/aderenza.dart';
import 'check_in.dart';
import 'paziente.dart';

/// Dati di un giorno della finestra del semaforo, così come arrivano dal
/// database: pasti previsti dalla versione del piano in vigore quel giorno e
/// check-in registrati. Il calcolo resta in Dart (`aderenzaGiorno`), così la
/// tabella dei punti non è copiata in SQL.
class GiornoSemaforo {
  const GiornoSemaforo({
    required this.data,
    required this.pastiPrevisti,
    required this.checkIn,
  });

  final DateTime data;
  final List<String> pastiPrevisti;
  final List<CheckIn> checkIn;

  double? get indice => aderenzaGiorno(pastiPrevisti, checkIn);
}

/// Riga della dashboard del nutrizionista (UC_GAD_1, RF_GAD_1, RF_GAD_2,
/// RF_GI_6): una per paziente, caricate tutte con **una** chiamata
/// (`dashboard_pazienti`, RNF_P_2).
class RigaDashboard {
  const RigaDashboard({
    required this.id,
    required this.nome,
    required this.stato,
    this.archiviatoDalPaziente = false,
    this.dataCollegamento,
    this.inizioPiano,
    this.giorni = const [],
    this.ultimoCheckIn,
    this.prossimaVisita,
    this.ultimaVisita,
  });

  final String id;
  final String nome;
  final StatoPaziente stato;
  final bool archiviatoDalPaziente;
  final DateTime? dataCollegamento;

  /// Inizio della versione corrente del piano; `null` senza piano.
  final DateTime? inizioPiano;

  /// Ieri, l'altro ieri, ... (al massimo `giorniSemaforo`).
  final List<GiornoSemaforo> giorni;
  final DateTime? ultimoCheckIn;
  final DateTime? prossimaVisita;
  final DateTime? ultimaVisita;

  /// Media degli ultimi 3 giorni (`null` = nessun dato).
  double? get media3Giorni =>
      aderenzaMedia3Giorni([for (final g in giorni) g.indice]);

  /// Semaforo del paziente rispetto a [oggi]. Solo per i pazienti attivi:
  /// gli archiviati restano fuori dal semaforo.
  Semaforo semaforoAl(DateTime oggi) => semaforoPaziente(
    indici: [for (final g in giorni) g.indice],
    ultimoCheckIn: ultimoCheckIn,
    inizioPiano: inizioPiano,
    oggi: oggi,
  );

  /// La riga come elemento dell'elenco pazienti (filtri e azioni esistenti).
  PazienteElenco get paziente => PazienteElenco(
    id: id,
    nome: nome,
    stato: stato,
    dataCollegamento: dataCollegamento,
    archiviatoDalPaziente: archiviatoDalPaziente,
  );
}

/// Ordine della dashboard: attivi per semaforo (rossi prima), poi per nome;
/// gli altri stati dopo, per nome.
List<RigaDashboard> ordinaDashboard(List<RigaDashboard> righe, DateTime oggi) {
  int peso(RigaDashboard r) => r.stato == StatoPaziente.attivo
      ? r.semaforoAl(oggi).priorita
      : Semaforo.values.length;
  return [...righe]..sort((a, b) {
    final p = peso(a).compareTo(peso(b));
    if (p != 0) return p;
    return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
  });
}
