import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/features/offerte/application/preferite_providers.dart';
import 'package:mycomicbrain/features/offerte/presentation/form_offerte.dart';

/// Sezione "Offerte" della voce Cerca (§37.2): la ricerca a mano.
class CercaOfferteSezione extends StatelessWidget {
  const CercaOfferteSezione({super.key});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Cerca un fumetto in vendita sul web, anche se non è nella tua '
            'collezione.',
            style: AppTypography.bodyMedium.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          FormOfferte(
            pulsante: 'Cerca Offerte',
            onCerca: (dati) => context.push(
              '/offerte',
              extra: FumettoCercato.aMano(
                titolo: dati.titolo,
                numero: dati.numero,
                lingua: dati.lingua,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const _RigaPreferite(),
        ],
      ),
    );
  }
}

/// Porta all'elenco delle Offerte preferite (§37.7). Conta solo ciò che è già
/// noto: qui non si ricontrolla nulla.
class _RigaPreferite extends ConsumerWidget {
  const _RigaPreferite();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conteggio = ref.watch(conteggioPreferiteProvider).valueOrNull;
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      onTap: () => unawaited(context.push('/offerte-preferite')),
      child: Row(
        children: [
          const Icon(Icons.favorite, size: 20, color: AppColors.accent),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Offerte preferite',
                  style: AppTypography.labelLarge.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
                if (conteggio != null)
                  Text(
                    _testo(conteggio.salvate, conteggio.scadute),
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textMuted,
                    ),
                  ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: AppColors.textMuted),
        ],
      ),
    );
  }

  static String _testo(int salvate, int scadute) {
    if (salvate == 0) return 'Nessuna salvata';
    return [
      if (salvate == 1) '1 salvata' else '$salvate salvate',
      if (scadute == 1) '1 scaduta' else if (scadute > 1) '$scadute scadute',
    ].join(', ');
  }
}
