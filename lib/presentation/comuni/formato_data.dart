import '../../domain/modelli/piano_alimentare.dart' show GiorniSettimana;

/// Date in italiano senza dipendere dai dati di `intl` (che andrebbero
/// inizializzati all'avvio): bastano nomi di giorni e mesi.
abstract final class FormatoData {
  static const _mesi = [
    'gennaio',
    'febbraio',
    'marzo',
    'aprile',
    'maggio',
    'giugno',
    'luglio',
    'agosto',
    'settembre',
    'ottobre',
    'novembre',
    'dicembre',
  ];

  /// "Venerdì 4 dicembre".
  static String lunga(DateTime d) =>
      '${GiorniSettimana.nome(d.weekday)} ${d.day} ${_mesi[d.month - 1]}';

  /// "ven 4 dic", per elenchi compatti.
  static String compatta(DateTime d) =>
      '${GiorniSettimana.abbreviato(d.weekday).toLowerCase()} ${d.day} '
      '${_mesi[d.month - 1].substring(0, 3)}';

  /// "04/12/2026".
  static String breve(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';

  /// "oggi", "ieri", "3 giorni fa" fino a una settimana, poi [compatta].
  static String relativa(DateTime d, DateTime oggi) {
    final a = DateTime(d.year, d.month, d.day);
    final o = DateTime(oggi.year, oggi.month, oggi.day);
    final giorni = (o.difference(a).inHours / 24).round();
    if (giorni == 0) return 'oggi';
    if (giorni == 1) return 'ieri';
    if (giorni > 1 && giorni <= 7) return '$giorni giorni fa';
    return compatta(d);
  }

  /// "ven 11 dic, 09:45".
  static String conOra(DateTime d) =>
      '${compatta(d)}, ${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';
}
