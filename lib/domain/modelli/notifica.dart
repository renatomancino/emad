import 'piano_alimentare.dart' show TipoPasto;

/// Notifiche dell'app (UC_GN_1, RF_GN_1-RF_GN_6). Una [Notifica] è una riga
/// della tabella `notifiche` (campanella); i promemoria locali sono
/// [PromemoriaLocale]. Nessun dato sanitario nei testi.

/// Tipi di notifica (enum `tipo_notifica`).
enum TipoNotifica {
  promemoriaPasto('promemoria_pasto'),
  promemoriaVisita('promemoria_visita'),
  commento('commento'),
  nuovoPiano('nuovo_piano'),
  visitaFissata('visita_fissata'),
  visitaSpostata('visita_spostata'),
  visitaAnnullata('visita_annullata'),
  visitaPrenotata('visita_prenotata'),
  finestraPrenotazione('finestra_prenotazione'),
  inattivita('inattivita');

  const TipoNotifica(this.valoreDb);

  final String valoreDb;

  static TipoNotifica daDb(String? v) => values.firstWhere(
    (t) => t.valoreDb == v,
    orElse: () => TipoNotifica.commento,
  );

  bool get suVisita => switch (this) {
    visitaFissata ||
    visitaSpostata ||
    visitaAnnullata ||
    visitaPrenotata ||
    promemoriaVisita ||
    finestraPrenotazione => true,
    _ => false,
  };
}

/// Una riga di `notifiche` per l'utente collegato.
class Notifica {
  const Notifica({
    required this.id,
    required this.tipo,
    required this.titolo,
    required this.orario,
    this.testo,
    this.riferimento = const {},
    this.lettaIl,
    this.consegnata = false,
  });

  final String id;
  final TipoNotifica tipo;
  final String titolo;
  final String? testo;

  /// Es. `{"check_in_id": ...}`, `{"paziente_id": ...}`: apre la schermata
  /// giusta al tocco.
  final Map<String, dynamic> riferimento;
  final DateTime orario;
  final DateTime? lettaIl;

  /// Già mostrata come notifica locale sul telefono (esito 'inviata').
  final bool consegnata;

  bool get nonLetta => lettaIl == null;

  Notifica copiaCon({DateTime? lettaIl, bool? consegnata}) => Notifica(
    id: id,
    tipo: tipo,
    titolo: titolo,
    testo: testo,
    riferimento: riferimento,
    orario: orario,
    lettaIl: lettaIl ?? this.lettaIl,
    consegnata: consegnata ?? this.consegnata,
  );
}

/// Preferenze dei promemoria (entity PreferenzeNotifiche, UC_GN_2,
/// RF_GN_2): interruttore generale, uno per tipo di pasto, uno per le
/// visite.
class PreferenzeNotifiche {
  const PreferenzeNotifiche({
    this.promemoriaPasti = true,
    this.promemoriaVisite = true,
    this.pastiDisattivati = const {},
  });

  final bool promemoriaPasti;
  final bool promemoriaVisite;

  /// Tipi di pasto con il promemoria spento (gli altri sono accesi).
  final Set<TipoPasto> pastiDisattivati;

  bool pastoAttivo(TipoPasto t) =>
      promemoriaPasti && !pastiDisattivati.contains(t);

  PreferenzeNotifiche copyWith({
    bool? promemoriaPasti,
    bool? promemoriaVisite,
    Set<TipoPasto>? pastiDisattivati,
  }) => PreferenzeNotifiche(
    promemoriaPasti: promemoriaPasti ?? this.promemoriaPasti,
    promemoriaVisite: promemoriaVisite ?? this.promemoriaVisite,
    pastiDisattivati: pastiDisattivati ?? this.pastiDisattivati,
  );

  /// Colonna `pasti_attivi` (jsonb: tipo -> bool).
  Map<String, bool> get pastiAttiviDb => {
    for (final t in TipoPasto.values) t.valoreDb: !pastiDisattivati.contains(t),
  };

  static Set<TipoPasto> disattivatiDaDb(Object? json) => {
    if (json is Map)
      for (final t in TipoPasto.values)
        if (json[t.valoreDb] == false) t,
  };
}

/// Un promemoria locale da programmare sul telefono: id stabile (per
/// annullarlo o sostituirlo), quando, titolo e testo generici.
class PromemoriaLocale {
  const PromemoriaLocale({
    required this.id,
    required this.quando,
    required this.titolo,
    required this.testo,
  });

  final int id;
  final DateTime quando;
  final String titolo;
  final String testo;

  @override
  String toString() => 'PromemoriaLocale($id, $quando, $testo)';
}
