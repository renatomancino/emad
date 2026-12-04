import 'piano_alimentare.dart' show TipoPasto;

/// Pasto non previsto dal piano (entity PastoExtra, RF_GD_6, UC_GD_2).
///
/// È una riga **distinta** dai check-in (tabella `pasti_extra`): non ha uno
/// stato né punti e non entra mai nell'indice di aderenza.
class PastoExtra {
  const PastoExtra({
    this.id,
    required this.data,
    this.tipo,
    this.etichetta,
    this.nota,
    this.creatoIl,
  });

  /// `null` finché il server non lo ha salvato.
  final String? id;

  /// Giorno del pasto (solo la data).
  final DateTime data;

  /// Tipo di pasto, facoltativo (colonna `tipo`, migrazione 010).
  final TipoPasto? tipo;

  /// Etichetta rapida (Pizza, Ristorante…) e/o nota breve: almeno una delle
  /// due (vincolo `pasti_extra_descritto`).
  final String? etichetta;
  final String? nota;

  /// Data e ora della segnalazione (UC_GD_2, passo 4).
  final DateTime? creatoIl;

  /// "Merenda · Dolce · Due biscotti".
  String get descrizione => [?tipo?.etichetta, ?etichetta, ?nota].join(' · ');
}
