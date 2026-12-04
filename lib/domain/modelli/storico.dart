import '../regole/aderenza.dart';
import 'check_in.dart';
import 'pasto_extra.dart';
import 'piano_alimentare.dart' show TipoPasto;

/// Storico dei check-in del paziente (UC_GD_3, RF_GD_8): modelli di sola
/// lettura, già pronti per l'elenco a giorni.

/// Commento del nutrizionista su un check-in (entity Commento, UC_GC_1).
class CommentoCheckIn {
  const CommentoCheckIn({
    this.id,
    required this.testo,
    required this.creatoIl,
    this.lettoIl,
  });

  /// Id della riga (serve alla modifica, UC_GC_1).
  final String? id;
  final String testo;
  final DateTime creatoIl;

  /// Quando il paziente l'ha letto (UC_GC_2); `null` = nuovo.
  final DateTime? lettoIl;

  bool get nonLetto => lettoIl == null;

  CommentoCheckIn conLettoIl(DateTime il) =>
      CommentoCheckIn(id: id, testo: testo, creatoIl: creatoIl, lettoIl: il);
}

/// Un check-in nello storico, con ciò che serve a mostrarlo senza altre
/// letture: tipo e orario del pasto, alternativa scelta e commenti.
class VoceStorico {
  const VoceStorico({
    required this.checkIn,
    required this.tipo,
    this.orario,
    this.alternativaNome,
    this.alternativaQuantitaG,
    this.commenti = const [],
  });

  final CheckIn checkIn;
  final TipoPasto tipo;
  final String? orario;

  /// Alimento e grammi dell'alternativa scelta, se lo stato è Alternativa.
  final String? alternativaNome;
  final double? alternativaQuantitaG;
  final List<CommentoCheckIn> commenti;
}

/// Un giorno dello storico.
class GiornoStorico {
  const GiornoStorico({
    required this.data,
    required this.voci,
    required this.pastiPrevisti,
    this.extra = const [],
  });

  final DateTime data;

  /// Check-in del giorno, in ordine di pasto (colazione → cena).
  final List<VoceStorico> voci;

  /// Id dei pasti previsti quel giorno dalla versione del piano a cui si
  /// riferiscono i check-in: servono all'indice di aderenza.
  final List<String> pastiPrevisti;

  /// Pasti extra: mostrati a parte, senza punteggio (RF_GD_6).
  final List<PastoExtra> extra;

  /// Indice di aderenza del giorno, con la stessa funzione di tutta l'app.
  double? get aderenza =>
      aderenzaGiorno(pastiPrevisti, voci.map((v) => v.checkIn));
}

/// Una pagina dello storico: i giorni con dati tra [dal] e [al] (dal più
/// recente) e se ce ne sono di più vecchi.
class PaginaStorico {
  const PaginaStorico({
    required this.giorni,
    required this.dal,
    required this.al,
    required this.altri,
  });

  final List<GiornoStorico> giorni;
  final DateTime dal;
  final DateTime al;

  /// `true` se prima di [dal] ci sono ancora check-in o pasti extra.
  final bool altri;
}

/// Un commento recente del nutrizionista con il pasto a cui si riferisce
/// (riepilogo della sezione Andamento, RF_GM_4, e schermata Commenti,
/// UC_GC_2).
class CommentoRecente {
  const CommentoRecente({
    this.id,
    required this.testo,
    required this.creatoIl,
    required this.dataPasto,
    this.tipo,
    this.lettoIl,
  });

  final String? id;
  final String testo;

  /// Quando il paziente l'ha letto (UC_GC_2); `null` = nuovo.
  final DateTime? lettoIl;

  bool get nonLetto => lettoIl == null;

  final DateTime creatoIl;

  /// Giorno del check-in commentato.
  final DateTime dataPasto;
  final TipoPasto? tipo;
}
