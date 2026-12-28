import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/condizioni_offerte.dart';
import 'package:mycomicbrain/features/offerte/application/offerte_providers.dart';

/// Il foglio delle condizioni (§37.8), per accettarle o, se già accettate,
/// per rileggerle e revocarle. [perCercare] quando a chiederle è una ricerca
/// in attesa, che parte appena si accetta.
Future<void> mostraCondizioniOfferte(
  BuildContext context, {
  bool perCercare = false,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  backgroundColor: AppColors.surfaceRaised,
  builder: (context) => _CondizioniOfferteSheet(perCercare: perCercare),
);

class _CondizioniOfferteSheet extends ConsumerWidget {
  const _CondizioniOfferteSheet({required this.perCercare});

  final bool perCercare;

  Future<void> _leggiTesto(BuildContext context, WidgetRef ref) async {
    const url = urlCondizioniOfferte;
    final aperto =
        url != null && await ref.read(apriSitoProvider)(Uri.parse(url));
    if (aperto || !context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surfaceRaised,
        title: const Text('Condizioni complete'),
        content: const Text(
          url == null
              ? 'Il testo completo non è ancora pubblicato.'
              : 'Non riesco ad aprire il testo completo. Riprova fra poco.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Chiudi'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accettazione = ref.watch(condizioniOfferteProvider);
    final notifier = ref.read(condizioniOfferteProvider.notifier);
    final testo = AppTypography.bodyMedium.copyWith(
      color: AppColors.textSecondary,
    );

    Future<void> chiudiDopo(Future<void> operazione) async {
      final navigator = Navigator.of(context);
      await operazione;
      if (navigator.mounted) navigator.pop();
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Condizioni delle Offerte',
              style: AppTypography.titleMedium.copyWith(
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Il fumetto che cerchi viene inviato a eBay e Shopify, che '
              "restituiscono gli annunci. L'acquisto avviene sui loro siti, "
              'alle loro condizioni.',
              style: testo,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              "L'app non è affiliata né approvata da eBay o Shopify. Puoi "
              'revocare quando vuoi da Impostazioni.',
              style: testo,
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => unawaited(_leggiTesto(context, ref)),
                child: const Text('Leggi il testo completo'),
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            if (accettazione == null) ...[
              FilledButton(
                onPressed: () => unawaited(chiudiDopo(notifier.accetta())),
                child: Text(perCercare ? 'Accetta e cerca' : 'Accetta'),
              ),
              const SizedBox(height: AppSpacing.xs),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Non ora'),
              ),
            ] else ...[
              Text(
                'Accettate il ${_data(accettazione.data.toLocal())}.',
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton(
                onPressed: () => unawaited(chiudiDopo(notifier.revoca())),
                child: const Text('Revoca'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _data(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/'
      '${d.month.toString().padLeft(2, '0')}/${d.year}';
}
