import 'package:material_ui/material_ui.dart';

import '../../core/costanti/testi.dart';
import '../comuni/segnaposto_page.dart';

/// Calendario delle visite (segnaposto, NP_2_NUT).
class CalendarioPage extends StatelessWidget {
  const CalendarioPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const SegnapostoPage(
      titolo: Testi.calendario,
      sottotitolo: 'Visite e orari liberi',
      icona: Icons.calendar_month,
      titoloVuoto: 'Agenda in arrivo',
      descrizione:
          'Qui vedrai le visite della settimana e del mese, gli orari liberi '
          'e le finestre di prenotazione dei tuoi pazienti.',
    );
  }
}
