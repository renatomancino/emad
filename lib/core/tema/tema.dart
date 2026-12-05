import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'transizioni.dart';

/// Famiglie di font incorporate in `assets/fonts/` (licenza SIL OFL).
/// Titoli ed etichette forti: Plus Jakarta Sans. Testo corrente: Inter.
const String fontTitoli = 'PlusJakartaSans';
const String fontTesto = 'Inter';

/// Valori della palette chiara, usati da [CenatoColori.chiaro].
abstract final class _Palette {
  static const sfondo = Color(0xFFF4F6F3);
  static const superficie = Color(0xFFFFFFFF);
  static const superficieAlta = Color(0xFFF0F4F1);
  static const bordo = Color(0xFFE3E9E4);
  static const bordoCampo = Color(0xFF7B8B81);
  static const testo = Color(0xFF14201A);
  static const testoSecondario = Color(0xFF55645C);

  /// Verde principale. Contrasto con il bianco circa 6,5:1 (WCAG AA, RNF_U_3).
  static const primario = Color(0xFF2F6B4F);
  static const sulPrimario = Color(0xFFFFFFFF);
  static const primarioTonale = Color(0xFFE2F1E8);
  static const errore = Color(0xFFB3261E);
  static const erroreTonale = Color(0xFFF9E8E6);
  static const avviso = Color(0xFF8A5A00);
  static const avvisoTonale = Color(0xFFFFF3D6);

  // Semaforo dell'aderenza (RF_GAD_2): invariato rispetto al RAD.
  static const semaforoVerde = Color(0xFF2E7D4F);
  static const semaforoGiallo = Color(0xFFB7791F);
  static const semaforoRosso = Color(0xFFC0392B);
  static const fotocamera = Color(0xFF000000);
  static const sullaFotocamera = Color(0xFFFFFFFF);

  // Intestazioni in evidenza (sfumatura verde) e accento caldo.
  static const eroeInizio = Color(0xFF32704F);
  static const eroeFine = Color(0xFF1D4A35);
  static const sullEroe = Color(0xFFFFFFFF);
  static const accento = Color(0xFFA24A24);
  static const accentoTonale = Color(0xFFFBEDE5);

  // Macronutrienti: sempre accompagnati dal nome, mai solo il colore.
  static const proteine = Color(0xFF3F68C8);
  static const carboidrati = Color(0xFFB57C12);
  static const grassi = Color(0xFFB4487A);
  static const ombra = Color(0x1F123B2A);
}

/// Valori della palette scura, usati da [CenatoColori.scuro]. Stessi ruoli
/// della chiara, con contrasti AA verificati in `test/tema_test.dart`.
abstract final class _PaletteScura {
  static const sfondo = Color(0xFF0E1411);
  static const superficie = Color(0xFF171F1B);
  static const superficieAlta = Color(0xFF1F2924);
  static const bordo = Color(0xFF2A3530);
  static const bordoCampo = Color(0xFF7A8D83);
  static const testo = Color(0xFFE7EFEA);
  static const testoSecondario = Color(0xFFA6B5AD);
  static const primario = Color(0xFF7FCBA2);
  static const sulPrimario = Color(0xFF0A2417);
  static const primarioTonale = Color(0xFF1E3A2C);
  static const errore = Color(0xFFF2B8B5);
  static const erroreTonale = Color(0xFF3D1F1D);
  static const avviso = Color(0xFFF3C871);
  static const avvisoTonale = Color(0xFF3A2E14);
  static const semaforoVerde = Color(0xFF5CC48A);
  static const semaforoGiallo = Color(0xFFE2AE48);
  static const semaforoRosso = Color(0xFFF07B6D);
  static const fotocamera = Color(0xFF000000);
  static const sullaFotocamera = Color(0xFFFFFFFF);
  static const eroeInizio = Color(0xFF2A6247);
  static const eroeFine = Color(0xFF133022);
  static const sullEroe = Color(0xFFF1F7F3);
  static const accento = Color(0xFFF0A07A);
  static const accentoTonale = Color(0xFF3B2519);
  static const proteine = Color(0xFF8FAEF5);
  static const carboidrati = Color(0xFFE8B95A);
  static const grassi = Color(0xFFEC92BA);
  static const ombra = Color(0x66000000);
}

/// Palette dell'app, registrata nel tema come estensione: così i colori
/// seguono il tema attivo e un tema scuro si aggiunge senza toccare le pagine.
@immutable
class CenatoColori extends ThemeExtension<CenatoColori> {
  const CenatoColori({
    required this.sfondo,
    required this.superficie,
    required this.bordo,
    required this.bordoCampo,
    required this.testo,
    required this.testoSecondario,
    required this.primario,
    required this.sulPrimario,
    required this.primarioTonale,
    required this.errore,
    required this.erroreTonale,
    required this.avviso,
    required this.avvisoTonale,
    required this.semaforoVerde,
    required this.semaforoGiallo,
    required this.semaforoRosso,
    required this.fotocamera,
    required this.sullaFotocamera,
    required this.superficieAlta,
    required this.eroeInizio,
    required this.eroeFine,
    required this.sullEroe,
    required this.accento,
    required this.accentoTonale,
    required this.proteine,
    required this.carboidrati,
    required this.grassi,
    required this.ombra,
  });

  /// Sfondo delle schermate.
  final Color sfondo;

  /// Sfondo di card, campi e barre.
  final Color superficie;

  /// Linee decorative (divisori, bordi di elementi non interattivi).
  final Color bordo;

  /// Bordo dei campi di testo: almeno 3:1 sulla superficie (WCAG 1.4.11).
  final Color bordoCampo;
  final Color testo;
  final Color testoSecondario;
  final Color primario;

  /// Colore di testo e icone sopra [primario].
  final Color sulPrimario;

  /// Fondo tenue del verde, per icone, badge e selezioni.
  final Color primarioTonale;
  final Color errore;

  /// Fondo tenue del rosso, per icone e badge di errore.
  final Color erroreTonale;

  /// Testo di avviso (giallo scuro) da usare su [avvisoTonale].
  final Color avviso;
  final Color avvisoTonale;
  final Color semaforoVerde;
  final Color semaforoGiallo;
  final Color semaforoRosso;

  /// Fondo dell'anteprima della fotocamera (scansione del codice a barre).
  final Color fotocamera;

  /// Testo, icone e cornice sopra [fotocamera].
  final Color sullaFotocamera;

  /// Fondo leggermente rialzato dentro le card (campi, gruppi, tracce).
  final Color superficieAlta;

  /// Sfumatura delle intestazioni in evidenza e testo sopra di essa.
  final Color eroeInizio;
  final Color eroeFine;
  final Color sullEroe;

  /// Accento caldo per dettagli (calorie, novità), con il suo fondo tenue.
  final Color accento;
  final Color accentoTonale;

  /// Macronutrienti nei grafici e nelle barre degli obiettivi.
  final Color proteine;
  final Color carboidrati;
  final Color grassi;

  /// Colore delle ombre morbide (card in evidenza, barra di navigazione).
  final Color ombra;

  static const chiaro = CenatoColori(
    sfondo: _Palette.sfondo,
    superficie: _Palette.superficie,
    bordo: _Palette.bordo,
    bordoCampo: _Palette.bordoCampo,
    testo: _Palette.testo,
    testoSecondario: _Palette.testoSecondario,
    primario: _Palette.primario,
    sulPrimario: _Palette.sulPrimario,
    primarioTonale: _Palette.primarioTonale,
    errore: _Palette.errore,
    erroreTonale: _Palette.erroreTonale,
    avviso: _Palette.avviso,
    avvisoTonale: _Palette.avvisoTonale,
    semaforoVerde: _Palette.semaforoVerde,
    semaforoGiallo: _Palette.semaforoGiallo,
    semaforoRosso: _Palette.semaforoRosso,
    fotocamera: _Palette.fotocamera,
    sullaFotocamera: _Palette.sullaFotocamera,
    superficieAlta: _Palette.superficieAlta,
    eroeInizio: _Palette.eroeInizio,
    eroeFine: _Palette.eroeFine,
    sullEroe: _Palette.sullEroe,
    accento: _Palette.accento,
    accentoTonale: _Palette.accentoTonale,
    proteine: _Palette.proteine,
    carboidrati: _Palette.carboidrati,
    grassi: _Palette.grassi,
    ombra: _Palette.ombra,
  );

  static const scuro = CenatoColori(
    sfondo: _PaletteScura.sfondo,
    superficie: _PaletteScura.superficie,
    bordo: _PaletteScura.bordo,
    bordoCampo: _PaletteScura.bordoCampo,
    testo: _PaletteScura.testo,
    testoSecondario: _PaletteScura.testoSecondario,
    primario: _PaletteScura.primario,
    sulPrimario: _PaletteScura.sulPrimario,
    primarioTonale: _PaletteScura.primarioTonale,
    errore: _PaletteScura.errore,
    erroreTonale: _PaletteScura.erroreTonale,
    avviso: _PaletteScura.avviso,
    avvisoTonale: _PaletteScura.avvisoTonale,
    semaforoVerde: _PaletteScura.semaforoVerde,
    semaforoGiallo: _PaletteScura.semaforoGiallo,
    semaforoRosso: _PaletteScura.semaforoRosso,
    fotocamera: _PaletteScura.fotocamera,
    sullaFotocamera: _PaletteScura.sullaFotocamera,
    superficieAlta: _PaletteScura.superficieAlta,
    eroeInizio: _PaletteScura.eroeInizio,
    eroeFine: _PaletteScura.eroeFine,
    sullEroe: _PaletteScura.sullEroe,
    accento: _PaletteScura.accento,
    accentoTonale: _PaletteScura.accentoTonale,
    proteine: _PaletteScura.proteine,
    carboidrati: _PaletteScura.carboidrati,
    grassi: _PaletteScura.grassi,
    ombra: _PaletteScura.ombra,
  );

  @override
  CenatoColori copyWith({
    Color? sfondo,
    Color? superficie,
    Color? bordo,
    Color? bordoCampo,
    Color? testo,
    Color? testoSecondario,
    Color? primario,
    Color? sulPrimario,
    Color? primarioTonale,
    Color? errore,
    Color? erroreTonale,
    Color? avviso,
    Color? avvisoTonale,
    Color? semaforoVerde,
    Color? semaforoGiallo,
    Color? semaforoRosso,
    Color? fotocamera,
    Color? sullaFotocamera,
    Color? superficieAlta,
    Color? eroeInizio,
    Color? eroeFine,
    Color? sullEroe,
    Color? accento,
    Color? accentoTonale,
    Color? proteine,
    Color? carboidrati,
    Color? grassi,
    Color? ombra,
  }) {
    return CenatoColori(
      sfondo: sfondo ?? this.sfondo,
      superficie: superficie ?? this.superficie,
      bordo: bordo ?? this.bordo,
      bordoCampo: bordoCampo ?? this.bordoCampo,
      testo: testo ?? this.testo,
      testoSecondario: testoSecondario ?? this.testoSecondario,
      primario: primario ?? this.primario,
      sulPrimario: sulPrimario ?? this.sulPrimario,
      primarioTonale: primarioTonale ?? this.primarioTonale,
      errore: errore ?? this.errore,
      erroreTonale: erroreTonale ?? this.erroreTonale,
      avviso: avviso ?? this.avviso,
      avvisoTonale: avvisoTonale ?? this.avvisoTonale,
      semaforoVerde: semaforoVerde ?? this.semaforoVerde,
      semaforoGiallo: semaforoGiallo ?? this.semaforoGiallo,
      semaforoRosso: semaforoRosso ?? this.semaforoRosso,
      fotocamera: fotocamera ?? this.fotocamera,
      sullaFotocamera: sullaFotocamera ?? this.sullaFotocamera,
      superficieAlta: superficieAlta ?? this.superficieAlta,
      eroeInizio: eroeInizio ?? this.eroeInizio,
      eroeFine: eroeFine ?? this.eroeFine,
      sullEroe: sullEroe ?? this.sullEroe,
      accento: accento ?? this.accento,
      accentoTonale: accentoTonale ?? this.accentoTonale,
      proteine: proteine ?? this.proteine,
      carboidrati: carboidrati ?? this.carboidrati,
      grassi: grassi ?? this.grassi,
      ombra: ombra ?? this.ombra,
    );
  }

  @override
  CenatoColori lerp(ThemeExtension<CenatoColori>? other, double t) {
    if (other is! CenatoColori) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return CenatoColori(
      sfondo: l(sfondo, other.sfondo),
      superficie: l(superficie, other.superficie),
      bordo: l(bordo, other.bordo),
      bordoCampo: l(bordoCampo, other.bordoCampo),
      testo: l(testo, other.testo),
      testoSecondario: l(testoSecondario, other.testoSecondario),
      primario: l(primario, other.primario),
      sulPrimario: l(sulPrimario, other.sulPrimario),
      primarioTonale: l(primarioTonale, other.primarioTonale),
      errore: l(errore, other.errore),
      erroreTonale: l(erroreTonale, other.erroreTonale),
      avviso: l(avviso, other.avviso),
      avvisoTonale: l(avvisoTonale, other.avvisoTonale),
      semaforoVerde: l(semaforoVerde, other.semaforoVerde),
      semaforoGiallo: l(semaforoGiallo, other.semaforoGiallo),
      semaforoRosso: l(semaforoRosso, other.semaforoRosso),
      fotocamera: l(fotocamera, other.fotocamera),
      sullaFotocamera: l(sullaFotocamera, other.sullaFotocamera),
      superficieAlta: l(superficieAlta, other.superficieAlta),
      eroeInizio: l(eroeInizio, other.eroeInizio),
      eroeFine: l(eroeFine, other.eroeFine),
      sullEroe: l(sullEroe, other.sullEroe),
      accento: l(accento, other.accento),
      accentoTonale: l(accentoTonale, other.accentoTonale),
      proteine: l(proteine, other.proteine),
      carboidrati: l(carboidrati, other.carboidrati),
      grassi: l(grassi, other.grassi),
      ombra: l(ombra, other.ombra),
    );
  }
}

/// Accesso breve alla palette del tema attivo. Senza estensione nel tema
/// (ad esempio un `MaterialApp` di prova) si usa la palette chiara.
extension CenatoColoriContesto on BuildContext {
  CenatoColori get colori =>
      Theme.of(this).extension<CenatoColori>() ?? CenatoColori.chiaro;
}

/// Area di tocco minima (RNF_U_3: almeno 48 dp).
const double areaToccoMinima = 48;

/// Spaziature dell'app, su una griglia di 4 dp: si usano queste invece di
/// numeri sparsi, così margini e distanze restano coerenti tra le schermate.
abstract final class Spazi {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double xxxl = 32;

  /// Margine orizzontale delle pagine.
  static const double pagina = 16;
}

/// Raggi degli angoli: piccoli per chip e icone, grandi per card e fogli.
abstract final class Raggi {
  static const double s = 10;
  static const double m = 14;
  static const double l = 22;
  static const double xl = 28;
}

/// Durate delle animazioni. Tutte si annullano con "riduci animazioni".
abstract final class Durate {
  static const breve = Duration(milliseconds: 150);
  static const media = Duration(milliseconds: 260);
  static const lunga = Duration(milliseconds: 450);
}

/// Ombre morbide e sfumature riusabili, prese dalla palette attiva.
extension CenatoDecorazioni on CenatoColori {
  /// Ombra ampia e leggera per elementi in evidenza (intestazioni, barra).
  List<BoxShadow> get ombraMorbida => [
    BoxShadow(color: ombra, blurRadius: 24, offset: const Offset(0, 8)),
  ];

  /// Ombra sottile per elementi piccoli sopra una superficie.
  List<BoxShadow> get ombraLeggera => [
    BoxShadow(
      color: ombra.withValues(alpha: ombra.a * 0.6),
      blurRadius: 10,
      offset: const Offset(0, 3),
    ),
  ];

  /// Sfumatura verde delle card in evidenza (Oggi, Andamento, dettaglio).
  LinearGradient get sfumaturaEroe => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [eroeInizio, eroeFine],
  );
}

TextTheme _testi(CenatoColori c, Brightness luminosita) {
  // Geometria (dimensioni) Material 3 già unita ai colori: senza, gli stili
  // copiati nel tema (titolo della barra, chip...) restano senza dimensione e
  // Flutter li disegna a 14 px.
  final colori = luminosita == Brightness.dark
      ? Typography.material2021().white
      : Typography.material2021().black;
  final base = Typography.englishLike2021
      .merge(colori)
      .apply(fontFamily: fontTesto, bodyColor: c.testo, displayColor: c.testo);

  TextStyle? titolo(TextStyle? stile, FontWeight peso, [double? spaziatura]) =>
      stile?.copyWith(
        fontFamily: fontTitoli,
        fontWeight: peso,
        letterSpacing: spaziatura,
      );

  return base.copyWith(
    displayLarge: titolo(base.displayLarge, FontWeight.w800, -1),
    displayMedium: titolo(base.displayMedium, FontWeight.w800, -0.8),
    displaySmall: titolo(base.displaySmall, FontWeight.w800, -0.6),
    headlineLarge: titolo(base.headlineLarge, FontWeight.w800, -0.5),
    headlineMedium: titolo(base.headlineMedium, FontWeight.w800, -0.4),
    headlineSmall: titolo(base.headlineSmall, FontWeight.w700, -0.2),
    titleLarge: titolo(base.titleLarge, FontWeight.w700, -0.1),
    titleMedium: titolo(base.titleMedium, FontWeight.w700),
    titleSmall: titolo(base.titleSmall, FontWeight.w600),
    bodyLarge: base.bodyLarge?.copyWith(height: 1.45),
    bodyMedium: base.bodyMedium?.copyWith(height: 1.4),
    labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    labelMedium: base.labelMedium?.copyWith(fontWeight: FontWeight.w600),
    labelSmall: base.labelSmall?.copyWith(
      fontWeight: FontWeight.w600,
      letterSpacing: 0.4,
    ),
  );
}

/// Transizioni di pagina: dissolvenza in avanti (Material 3) ovunque, con
/// "riduci animazioni" rispettato. iOS e macOS tengono quelle predefinite
/// (scorrimento con il gesto "indietro").
PageTransitionsTheme _transizioniDiPagina() {
  const dissolvenza = TransizionePagina(FadeForwardsPageTransitionsBuilder());
  return PageTransitionsTheme(
    builders: {
      ...const PageTransitionsTheme().builders,
      TargetPlatform.android: dissolvenza,
      TargetPlatform.fuchsia: dissolvenza,
      TargetPlatform.linux: dissolvenza,
      TargetPlatform.windows: dissolvenza,
    },
  );
}

/// Tema Material 3 dell'app, chiaro (predefinito) o scuro: stile "app
/// salute" con card pulite dal bordo sottile, intestazioni in evidenza,
/// controlli a pillola. L'app segue il tema scelto nel telefono.
///
/// Il testo segue la dimensione scelta nelle impostazioni del telefono
/// (testo ridimensionabile, RNF_U_3): non si fissano scale nel codice.
ThemeData temaCenato({Brightness luminosita = Brightness.light}) {
  final scuro = luminosita == Brightness.dark;
  final c = scuro ? CenatoColori.scuro : CenatoColori.chiaro;
  final testi = _testi(c, luminosita);

  final schema = ColorScheme.fromSeed(
    seedColor: c.primario,
    brightness: luminosita,
    primary: c.primario,
    onPrimary: c.sulPrimario,
    primaryContainer: c.primarioTonale,
    onPrimaryContainer: c.primario,
    secondaryContainer: c.primarioTonale,
    onSecondaryContainer: c.primario,
    surface: c.superficie,
    onSurface: c.testo,
    onSurfaceVariant: c.testoSecondario,
    surfaceContainerHighest: c.superficieAlta,
    outline: c.bordoCampo,
    outlineVariant: c.bordo,
    error: c.errore,
    surfaceTint: Colors.transparent,
  );

  final forma = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Raggi.m),
  );
  const dimensioneMinima = Size(areaToccoMinima, 52);
  final testoBottoni = testi.labelLarge!.copyWith(
    fontSize: 16,
    fontWeight: FontWeight.w700,
  );

  OutlineInputBorder bordoCampo(Color colore, [double spessore = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(Raggi.m),
        borderSide: BorderSide(color: colore, width: spessore),
      );

  return ThemeData(
    useMaterial3: true,
    brightness: luminosita,
    colorScheme: schema,
    textTheme: testi,
    scaffoldBackgroundColor: c.sfondo,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    splashFactory: InkSparkle.splashFactory,
    extensions: [c],
    pageTransitionsTheme: _transizioniDiPagina(),
    appBarTheme: AppBarTheme(
      backgroundColor: c.sfondo,
      foregroundColor: c.testo,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: testi.titleLarge?.copyWith(fontSize: 20),
      systemOverlayStyle: scuro
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: c.superficie,
      elevation: 0,
      shadowColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Raggi.l),
        side: BorderSide(color: c.bordo),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: dimensioneMinima,
        shape: forma,
        textStyle: testoBottoni,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: dimensioneMinima,
        shape: forma,
        foregroundColor: c.testo,
        side: BorderSide(color: c.bordoCampo),
        textStyle: testoBottoni,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(areaToccoMinima, areaToccoMinima),
        textStyle: testoBottoni,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        minimumSize: const Size(areaToccoMinima, areaToccoMinima),
      ),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: c.primario,
      foregroundColor: c.sulPrimario,
      elevation: 2,
      focusElevation: 2,
      hoverElevation: 3,
      highlightElevation: 1,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Raggi.l),
      ),
      extendedTextStyle: testoBottoni,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: c.superficie,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      labelStyle: testi.bodyLarge?.copyWith(color: c.testoSecondario),
      floatingLabelStyle: testi.bodyMedium?.copyWith(
        color: c.primario,
        fontWeight: FontWeight.w600,
      ),
      hintStyle: testi.bodyLarge?.copyWith(color: c.testoSecondario),
      prefixIconColor: c.testoSecondario,
      suffixIconColor: c.testoSecondario,
      border: bordoCampo(c.bordoCampo),
      enabledBorder: bordoCampo(c.bordoCampo),
      focusedBorder: bordoCampo(c.primario, 2),
      errorBorder: bordoCampo(c.errore),
      focusedErrorBorder: bordoCampo(c.errore, 2),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: c.superficie,
      surfaceTintColor: Colors.transparent,
      elevation: 3,
      shadowColor: c.ombra,
      indicatorColor: c.primarioTonale,
      indicatorShape: const StadiumBorder(),
      height: 72,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith(
        (stati) => IconThemeData(
          size: 26,
          color: stati.contains(WidgetState.selected)
              ? c.primario
              : c.testoSecondario,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (stati) => TextStyle(
          fontFamily: fontTesto,
          fontSize: 13,
          fontWeight: stati.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: stati.contains(WidgetState.selected)
              ? c.primario
              : c.testoSecondario,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: c.primario,
      unselectedLabelColor: c.testoSecondario,
      labelStyle: testi.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      unselectedLabelStyle: testi.labelLarge,
      indicatorColor: c.primario,
      indicatorSize: TabBarIndicatorSize.label,
      dividerColor: c.bordo,
      tabAlignment: TabAlignment.start,
      overlayColor: WidgetStatePropertyAll(c.primarioTonale),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: c.superficie,
      selectedColor: c.primario,
      checkmarkColor: c.sulPrimario,
      side: WidgetStateBorderSide.resolveWith(
        (stati) => stati.contains(WidgetState.selected)
            ? BorderSide(color: c.primario, width: 1.5)
            : BorderSide(color: c.bordo),
      ),
      shape: const StadiumBorder(),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      labelStyle: testi.labelLarge?.copyWith(color: c.testo),
      secondaryLabelStyle: testi.labelLarge?.copyWith(
        color: c.sulPrimario,
        fontWeight: FontWeight.w700,
      ),
    ),
    listTileTheme: ListTileThemeData(
      iconColor: c.testoSecondario,
      titleTextStyle: testi.titleMedium,
      subtitleTextStyle: testi.bodyMedium?.copyWith(color: c.testoSecondario),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Raggi.m),
      ),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (stati) => stati.contains(WidgetState.selected)
            ? Colors.transparent
            : c.bordoCampo,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: c.testo,
      contentTextStyle: testi.bodyMedium?.copyWith(color: c.sfondo),
      actionTextColor: c.primarioTonale,
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      shape: forma,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: c.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Raggi.xl),
      ),
      titleTextStyle: testi.titleLarge,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: c.superficie,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: c.bordoCampo,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Raggi.xl)),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: c.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Raggi.m),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: c.superficie,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Raggi.xl),
      ),
    ),
    dividerTheme: DividerThemeData(color: c.bordo, space: 1),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: c.primario,
      linearTrackColor: c.superficieAlta,
      circularTrackColor: c.superficieAlta,
    ),
  );
}
