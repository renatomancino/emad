import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/tema/tema.dart';
import '../../domain/modelli/misura_peso.dart';
import '../../domain/regole/andamento.dart';
import '../../domain/regole/check_in.dart' show soloData;
import '../../domain/repository/misure_repository.dart';
import '../../domain/repository/pazienti_repository.dart' show ErroreOperazione;
import 'controlli.dart';
import 'formato_data.dart';

/// Foglio "Registra peso" (UC_GM_1, SC_GM_1): campo numerico in kg, data
/// predefinita oggi (si può scegliere un giorno passato), validazione
/// 20–300 kg con un decimale. Lo usano il paziente e il nutrizionista
/// durante la visita.
///
/// Se quel giorno c'è già un peso chiede se sostituirlo (una misura al
/// giorno). Il salvataggio avviene nel foglio: se fallisce resta aperto con
/// "Riprova" e i dati scritti. Restituisce la misura salvata.
Future<MisuraPeso?> registraPeso(
  BuildContext context, {
  required MisureRepository repository,
  required String pazienteId,
  required DateTime adesso,
}) => showModalBottomSheet<MisuraPeso>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _FoglioPeso(
    repository: repository,
    pazienteId: pazienteId,
    oggi: soloData(adesso),
  ),
);

class _FoglioPeso extends StatefulWidget {
  const _FoglioPeso({
    required this.repository,
    required this.pazienteId,
    required this.oggi,
  });

  final MisureRepository repository;
  final String pazienteId;
  final DateTime oggi;

  @override
  State<_FoglioPeso> createState() => _FoglioPesoState();
}

class _FoglioPesoState extends State<_FoglioPeso> {
  final _peso = TextEditingController();
  late DateTime _data = widget.oggi;
  String? _erroreCampo;
  String? _erroreInvio;
  bool _inCorso = false;

  @override
  void dispose() {
    _peso.dispose();
    super.dispose();
  }

  Future<void> _scegliData() async {
    final scelta = await showDatePicker(
      context: context,
      initialDate: _data,
      firstDate: widget.oggi.subtract(const Duration(days: 365)),
      // Niente pesi nel futuro.
      lastDate: widget.oggi,
      helpText: 'Giorno della misura',
    );
    if (scelta != null) setState(() => _data = soloData(scelta));
  }

  Future<void> _salva({bool sostituisci = false}) async {
    final errore = validaPeso(_peso.text);
    setState(() {
      _erroreCampo = errore;
      _erroreInvio = null;
    });
    if (errore != null || _inCorso) return;
    setState(() => _inCorso = true);
    try {
      final salvata = await widget.repository.registraPeso(
        widget.pazienteId,
        data: _data,
        valoreKg: leggiPeso(_peso.text),
        sostituisci: sostituisci,
      );
      if (mounted) Navigator.of(context).pop(salvata);
    } on ErroreOperazione catch (e) {
      if (!mounted) return;
      setState(() => _inCorso = false);
      if (e.codice == 'peso_esistente') {
        // Una misura al giorno: la seconda sostituisce la prima, con
        // conferma (scheda Peso, casi limite).
        final ok = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Sostituire il peso?'),
            content: Text(
              'Per ${FormatoData.lunga(_data).toLowerCase()} c\'è già un '
              'peso registrato: verrà sostituito.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Annulla'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sostituisci'),
              ),
            ],
          ),
        );
        if (ok == true && mounted) await _salva(sostituisci: true);
        return;
      }
      setState(() => _erroreInvio = e.messaggio);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _inCorso = false;
        _erroreInvio = 'Connessione non riuscita. Controlla la rete e riprova.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final testo = Theme.of(context).textTheme;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          key: const Key('foglio-peso'),
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Registra peso', style: testo.titleMedium),
              const SizedBox(height: 16),
              TextField(
                key: const Key('campo-peso'),
                controller: _peso,
                autofocus: true,
                enabled: !_inCorso,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  LengthLimitingTextInputFormatter(6),
                ],
                decoration: InputDecoration(
                  labelText: 'Peso',
                  suffixText: 'kg',
                  errorText: _erroreCampo,
                ),
                onSubmitted: (_) => _salva(),
              ),
              const SizedBox(height: 8),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.calendar_today_outlined,
                  color: context.colori.primario,
                ),
                title: Text(
                  _data == widget.oggi
                      ? 'Oggi, ${FormatoData.breve(_data)}'
                      : FormatoData.lunga(_data),
                ),
                trailing: const Text('Cambia'),
                onTap: _inCorso ? null : _scegliData,
              ),
              if (_erroreInvio != null) ...[
                const SizedBox(height: 8),
                MessaggioErrore(
                  messaggio: 'Peso non salvato. $_erroreInvio',
                  onRiprova: _inCorso ? null : _salva,
                ),
              ],
              const SizedBox(height: 8),
              PulsantePrimario(
                etichetta: 'Salva',
                inCorso: _inCorso,
                onPressed: _salva,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
