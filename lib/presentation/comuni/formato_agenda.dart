import '../../domain/modelli/visita.dart';
import '../../domain/regole/fuso_agenda.dart';
import 'formato_data.dart';

/// Date e orari dell'agenda in italiano e in **ora di Roma**, qualunque sia
/// il fuso del telefono (scheda "Disponibilità": non si lavora in UTC
/// nell'interfaccia).
abstract final class FormatoAgenda {
  static String _d2(int n) => n.toString().padLeft(2, '0');

  /// "14:30".
  static String ora(DateTime d) {
    final r = inRoma(d);
    return '${_d2(r.hour)}:${_d2(r.minute)}';
  }

  /// "14:00–14:45".
  static String fasciaOraria(Intervallo i) => '${ora(i.inizio)}–${ora(i.fine)}';

  /// "gio 14 gen, 14:30".
  static String conOra(DateTime d) => FormatoData.conOra(inRoma(d));

  /// "gio 14 gen" per una **data di calendario** (senza ora): non si
  /// converte di fuso, a differenza di [giorno].
  static String data(DateTime d) => FormatoData.compatta(d);

  /// "Giovedì 14 gennaio" per una data di calendario.
  static String dataLunga(DateTime d) => FormatoData.lunga(d);

  /// "gio 14 gen" per un istante.
  static String giorno(DateTime d) => FormatoData.compatta(inRoma(d));

  /// "Giovedì 14 gennaio".
  static String giornoLungo(DateTime d) => FormatoData.lunga(inRoma(d));

  /// "Giovedì 14 gennaio, 14:30".
  static String lungaConOra(DateTime d) => '${giornoLungo(d)}, ${ora(d)}';

  /// "14 gen – 20 gen 2026" per l'intestazione della settimana.
  static String settimana(DateTime lunedi) {
    final domenica = DateTime(lunedi.year, lunedi.month, lunedi.day + 6);
    final a = FormatoData.compatta(lunedi).split(' ');
    final b = FormatoData.compatta(domenica).split(' ');
    return '${a[1]} ${a[2]} – ${b[1]} ${b[2]} ${domenica.year}';
  }

  /// Mese e anno, "dicembre 2026".
  static String mese(DateTime d) {
    final lunga = FormatoData.lunga(DateTime(d.year, d.month, 1)).split(' ');
    return '${lunga[2]} ${d.year}';
  }
}

/// Lunedì della settimana che contiene [d] (data di calendario).
DateTime lunediDellaSettimana(DateTime d) =>
    DateTime(d.year, d.month, d.day - (d.weekday - 1));
