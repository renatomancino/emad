import '../domain/repository/agenda_repository.dart';
import '../domain/repository/alimenti_repository.dart';
import '../domain/repository/auth_repository.dart';
import '../domain/repository/check_in_repository.dart';
import '../data/dispositivo/file_csv_dispositivo.dart';
import '../domain/repository/collegamento_repository.dart';
import '../domain/repository/commenti_repository.dart';
import '../domain/repository/misure_repository.dart';
import '../domain/repository/file_csv.dart';
import '../domain/repository/modelli_repository.dart';
import '../domain/repository/notifiche_repository.dart';
import '../domain/repository/obiettivi_repository.dart';
import '../domain/repository/pazienti_repository.dart';
import '../domain/repository/piani_repository.dart';
import '../domain/repository/profilo_repository.dart';
import '../domain/repository/promemoria_locali.dart';

/// Repository usati dalle schermate. Creati in main.dart (Supabase o finti)
/// e passati al router: le schermate non conoscono Supabase.
class Dipendenze {
  const Dipendenze({
    required this.auth,
    required this.pazienti,
    required this.abbonamento,
    required this.collegamento,
    required this.profilo,
    required this.alimenti,
    required this.obiettivi,
    required this.piani,
    required this.modelli,
    required this.checkIn,
    required this.misure,
    required this.commenti,
    required this.notifiche,
    required this.promemoria,
    required this.agenda,
    this.fileCsv = const FileCsvDispositivo(),
  });

  final AuthRepository auth;
  final PazientiRepository pazienti;
  final AbbonamentoRepository abbonamento;
  final CollegamentoRepository collegamento;
  final ProfiloRepository profilo;
  final AlimentiRepository alimenti;
  final ObiettiviRepository obiettivi;
  final PianiRepository piani;
  final ModelliRepository modelli;

  /// Check-in dei pasti del paziente (UC_GD_1).
  final CheckInRepository checkIn;

  /// Misure di peso (UC_GM_1), per paziente e nutrizionista.
  final MisureRepository misure;

  /// Commenti del nutrizionista ai check-in (UC_GC_1).
  final CommentiRepository commenti;

  /// Notifiche in app (campanella) e preferenze dei promemoria (UC_GN_1,
  /// UC_GN_2).
  final NotificheRepository notifiche;

  /// Notifiche locali del telefono (RNF_IN_2, docs/notifiche.md).
  final PromemoriaLocali promemoria;

  /// Agenda delle visite: disponibilità, calendario, prenotazioni
  /// (UC_GV_1-UC_GV_4).
  final AgendaRepository agenda;

  /// Scelta e salvataggio dei file CSV (RF_GP_10, RF_GP_11); i test ne
  /// passano uno finto.
  final FileCsv fileCsv;
}
