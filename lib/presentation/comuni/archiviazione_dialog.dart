import 'package:material_ui/material_ui.dart';

/// Conferma dell'archiviazione (UC_GI_4, RF_GI_4): il paziente non si
/// elimina, si archivia. Usata dal dettaglio paziente.
Future<bool> confermaArchiviazione(
  BuildContext context, {
  required String nome,
  required bool pianoFree,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Archiviare $nome?'),
      content: Text(
        'Il paziente non viene eliminato: lo storico resta consultabile e '
        'puoi riattivarlo in seguito. Le visite future vengono annullate.\n\n'
        '${pianoFree ? 'Nel piano Free l\'archiviazione non libera il posto.' : 'Nel tuo piano l\'archiviazione libera un posto.'}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Annulla'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Archivia'),
        ),
      ],
    ),
  );
  return ok == true;
}
