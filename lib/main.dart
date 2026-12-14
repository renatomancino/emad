import 'dart:async';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config/env.dart';
import 'core/costanti/testi.dart';
import 'core/dipendenze.dart';
import 'core/router/router.dart';
import 'core/tema/tema.dart';
import 'data/alimenti_repository.dart';
import 'data/finto/check_in_finti.dart';
import 'data/finto/dieta_finta.dart';
import 'data/finto/dashboard_finta.dart';
import 'data/finto/dipendenze_finte.dart';
import 'data/open_food_facts/open_food_facts_client.dart';
import 'data/supabase/agenda_repository_supabase.dart';
import 'data/supabase/alimenti_cache_supabase.dart';
import 'data/supabase/collegamento_repository_supabase.dart';
import 'data/notifiche_service.dart';
import 'data/supabase/commenti_repository_supabase.dart';
import 'data/supabase/notifiche_repository_supabase.dart';
import 'data/supabase/check_in_repository_supabase.dart';
import 'data/supabase/misure_repository_supabase.dart';
import 'data/supabase/modelli_repository_supabase.dart';
import 'data/supabase/obiettivi_repository_supabase.dart';
import 'data/supabase/pazienti_repository_supabase.dart';
import 'data/supabase/piani_repository_supabase.dart';
import 'data/supabase/profilo_repository_supabase.dart';
import 'data/supabase/supabase_auth_repository.dart';
import 'data/supabase/supabase_service.dart';
import 'domain/modelli/profilo.dart';
import 'presentation/comuni/errore_configurazione_page.dart';

/// Ruolo simulato per provare la navigazione senza Supabase:
/// `flutter run --dart-define=CENATO_RUOLO_FINTO=paziente` (o `nutrizionista`).
const _ruoloFinto = String.fromEnvironment('CENATO_RUOLO_FINTO');

/// Solo con `CENATO_RUOLO_FINTO=paziente`: piano di prova nella sezione
/// Dieta. Predefinito "con piano"; con
/// `--dart-define=CENATO_DIETA_FINTA=senza_piano` ci sono solo gli obiettivi
/// e la sezione mostra lo stato vuoto (docs/prova-dieta.md).
const _dietaFinta = String.fromEnvironment('CENATO_DIETA_FINTA');

/// Solo con i dati finti, per provare sull'emulatore ciò che una rete vera
/// non permette di ripetere a comando (RNF_A_1, docs/prova-check-in.md):
/// - `instabile`: il primo invio di ogni check-in, pasto extra e peso
///   fallisce come un errore di rete, il secondo riesce;
/// - `lenta`: ogni invio aspetta 3 secondi (salvataggio in corso, niente
///   doppio invio);
/// - `assente`: check-in, storico, pesi e commenti non rispondono per i primi 60
///   secondi dall'avvio, poi la "rete" torna (errore e "Riprova");
/// - `interrotta`: tutto funziona per 20 secondi, poi la rete manca per 60
///   (per vedere l'errore di una schermata già aperta, es. lo Storico).
const _reteFinta = String.fromEnvironment('CENATO_RETE_FINTA');

/// Solo con i dati finti: `--dart-define=CENATO_DATI_FINTI=pochi` carica 3
/// giorni di check-in e un solo peso, per i messaggi "pochi dati" della
/// sezione Andamento (docs/prova-andamento.md).
const _datiFinti = String.fromEnvironment('CENATO_DATI_FINTI');

/// Solo con i dati finti: `--dart-define=CENATO_NOTIFICHE_VERE=si` usa le
/// notifiche locali vere del telefono (permesso, promemoria, avvisi) invece
/// di quelle finte che non mostrano nulla (docs/notifiche.md).
const _notificheVere = String.fromEnvironment('CENATO_NOTIFICHE_VERE');

/// Punto di ingresso: legge `.env`, inizializza Supabase e avvia l'app.
/// Se la configurazione non è valida mostra un messaggio chiaro invece
/// di chiudersi (RNF_A_2).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (_ruoloFinto.isNotEmpty) {
    final ruolo = Ruolo.daDb(_ruoloFinto);
    final finte = DipendenzeFinte(ruolo: ruolo);
    if (_notificheVere == 'si') finte.promemoriaVere = NotificheService();
    // I dati di prova della Dieta si caricano solo qui, non in
    // DipendenzeFinte: i test partono sempre senza piani.
    if (ruolo == Ruolo.paziente) {
      await DietaFinta.carica(finte, conPiano: _dietaFinta != 'senza_piano');
      // Check-in dei giorni passati (storico e andamento), solo con il piano.
      await CheckInFinti.carica(
        finte,
        quantiGiorni: _datiFinti == 'pochi' ? 3 : CheckInFinti.giorni,
      );
    } else {
      // Dashboard e dettaglio paziente: verde, giallo, rosso, nessun dato.
      await DashboardFinta.carica(finte);
    }
    // Rete finta giù o su per tutti i repository che la simulano: check-in,
    // storico, pesi e commenti del nutrizionista (UC_GC_1).
    void reteFintaAssente(bool giu) {
      finte.checkIn.nonRaggiungibile = giu;
      finte.misure.nonRaggiungibile = giu;
      finte.commenti.nonRaggiungibile = giu;
    }

    switch (_reteFinta) {
      case 'instabile':
        finte.checkIn.instabile = true;
        finte.misure.instabile = true;
      case 'lenta':
        finte.checkIn.ritardo = const Duration(seconds: 3);
      case 'assente':
        reteFintaAssente(true);
        Timer(const Duration(seconds: 60), () => reteFintaAssente(false));
      case 'interrotta':
        Timer(const Duration(seconds: 20), () => reteFintaAssente(true));
        Timer(const Duration(seconds: 80), () => reteFintaAssente(false));
    }
    runApp(CenatoApp(dip: finte.dip));
    return;
  }

  try {
    final config = await EnvConfig.load();
    await SupabaseService.inizializza(config);
  } on EnvConfigException catch (e) {
    runApp(CenatoErroreApp(messaggio: e.message));
    return;
  } catch (e) {
    // Nessun dato sanitario qui: si registra solo il tipo di errore.
    debugPrint('Inizializzazione di Supabase non riuscita: ${e.runtimeType}');
    runApp(
      const CenatoErroreApp(
        messaggio:
            'Impossibile collegarsi a Supabase.\n'
            'Controlla SUPABASE_URL e SUPABASE_ANON_KEY nel file .env.',
      ),
    );
    return;
  }

  final db = SupabaseService.client;
  final auth = SupabaseAuthRepository(db);
  runApp(
    CenatoApp(
      dip: Dipendenze(
        auth: auth,
        pazienti: PazientiRepositorySupabase(db),
        abbonamento: AbbonamentoRepositorySupabase(db),
        collegamento: CollegamentoRepositorySupabase(db),
        profilo: ProfiloRepositorySupabase(db, auth),
        alimenti: AlimentiRepositoryImpl(
          cache: AlimentiCacheSupabase(db),
          online: OpenFoodFactsClient(),
        ),
        obiettivi: ObiettiviRepositorySupabase(db),
        piani: PianiRepositorySupabase(db),
        modelli: ModelliRepositorySupabase(db),
        checkIn: CheckInRepositorySupabase(db),
        misure: MisureRepositorySupabase(db),
        commenti: CommentiRepositorySupabase(db),
        notifiche: NotificheRepositorySupabase(db),
        promemoria: NotificheService(),
        agenda: AgendaRepositorySupabase(db),
      ),
    ),
  );
}

/// Radice dell'app: tema e router con reindirizzamento per ruolo.
class CenatoApp extends StatefulWidget {
  const CenatoApp({super.key, required this.dip});

  final Dipendenze dip;

  @override
  State<CenatoApp> createState() => _CenatoAppState();
}

class _CenatoAppState extends State<CenatoApp> {
  late final GoRouter _router = creaRouter(widget.dip);

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: Testi.nomeApp,
      debugShowCheckedModeBanner: false,
      theme: temaCenato(),
      darkTheme: temaCenato(luminosita: Brightness.dark),
      themeMode: ThemeMode.system,
      routerConfig: _router,
    );
  }
}

/// App minima mostrata quando `.env` manca o non è valido.
class CenatoErroreApp extends StatelessWidget {
  const CenatoErroreApp({super.key, required this.messaggio});

  final String messaggio;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: Testi.nomeApp,
      debugShowCheckedModeBanner: false,
      theme: temaCenato(),
      darkTheme: temaCenato(luminosita: Brightness.dark),
      home: SchermataErroreConfigurazione(messaggio: messaggio),
    );
  }
}
