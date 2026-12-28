import 'package:flutter/material.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

typedef DatiRicerca = ({String titolo, String? numero, LinguaFumetto? lingua});

/// Titolo, numero e lingua: la ricerca a mano e "Modifica ricerca" (§37.2).
class FormOfferte extends StatefulWidget {
  const FormOfferte({
    required this.pulsante,
    required this.onCerca,
    this.iniziale,
    super.key,
  });

  final String pulsante;
  final ValueChanged<DatiRicerca> onCerca;
  final FumettoCercato? iniziale;

  @override
  State<FormOfferte> createState() => _FormOfferteState();
}

class _FormOfferteState extends State<FormOfferte> {
  late final _titolo = TextEditingController(text: widget.iniziale?.titolo);
  late final _numero = TextEditingController(text: widget.iniziale?.numero);
  late LinguaFumetto? _lingua = widget.iniziale?.lingua;
  bool _titoloMancante = false;

  @override
  void dispose() {
    _titolo.dispose();
    _numero.dispose();
    super.dispose();
  }

  void _cerca() {
    final titolo = _titolo.text.trim();
    if (titolo.isEmpty) {
      setState(() => _titoloMancante = true);
      return;
    }
    FocusScope.of(context).unfocus();
    final numero = _numero.text.trim();
    widget.onCerca((
      titolo: titolo,
      numero: numero.isEmpty ? null : numero,
      lingua: _lingua,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _titolo,
          textCapitalization: TextCapitalization.sentences,
          textInputAction: TextInputAction.next,
          onChanged: (_) {
            if (_titoloMancante) setState(() => _titoloMancante = false);
          },
          decoration: InputDecoration(
            labelText: 'Titolo o Serie',
            errorText: _titoloMancante ? 'Scrivi almeno il titolo' : null,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        TextField(
          controller: _numero,
          textInputAction: TextInputAction.search,
          onSubmitted: (_) => _cerca(),
          decoration: const InputDecoration(labelText: 'Numero (facoltativo)'),
        ),
        const SizedBox(height: AppSpacing.sm),
        DropdownButtonFormField<LinguaFumetto?>(
          initialValue: _lingua,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Lingua'),
          items: [
            const DropdownMenuItem(child: Text('Qualsiasi')),
            for (final lingua in LinguaFumetto.values)
              DropdownMenuItem(value: lingua, child: Text(lingua.etichetta)),
          ],
          onChanged: (lingua) => setState(() => _lingua = lingua),
        ),
        const SizedBox(height: AppSpacing.md),
        FilledButton(onPressed: _cerca, child: Text(widget.pulsante)),
      ],
    );
  }
}
