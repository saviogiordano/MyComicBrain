import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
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
        ],
      ),
    );
  }
}
