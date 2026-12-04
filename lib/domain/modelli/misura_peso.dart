/// Peso del paziente in una data (entity MisuraPeso, RF_GM_1, UC_GM_1).
/// Una sola misura per paziente e giorno (vincolo `unique`).
class MisuraPeso {
  const MisuraPeso({
    this.id,
    required this.data,
    required this.valoreKg,
    this.inseritaDa,
  });

  final String? id;

  /// Giorno della misura (solo la data).
  final DateTime data;

  /// Peso in kg, un decimale.
  final double valoreKg;

  /// Id dell'utente che l'ha inserita (paziente, o nutrizionista durante la
  /// visita): solo lui può correggerla (policy `misure_peso_update`).
  final String? inseritaDa;
}
