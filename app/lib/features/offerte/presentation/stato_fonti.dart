import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/siti_senza_api.dart';
import 'package:mycomicbrain/features/offerte/application/offerte_providers.dart';

/// "alle 9:00", o "domani alle 9:00", nel fuso dell'utente (§37.6).
String quandoRiprende(DateTime riprendeAlle, DateTime adesso) {
  final ora = riprendeAlle.toLocal();
  final oggi = adesso.toLocal();
  final giorni = DateTime.utc(
    ora.year,
    ora.month,
    ora.day,
  ).difference(DateTime.utc(oggi.year, oggi.month, oggi.day)).inDays;
  final minuti = ora.minute.toString().padLeft(2, '0');
  final giorno = switch (giorni) {
    0 => '',
    1 => 'domani ',
    _ => 'il ${ora.day}/${ora.month} ',
  };
  return '${giorno}alle ${ora.hour}:$minuti';
}

/// "eBay torna disponibile alle 9:00", se la quota è ancora esaurita.
String? avvisoQuota(FonteOfferte fonte, Object? errore, DateTime adesso) {
  final riprende = quotaEsauritaFino(errore, adesso);
  return riprende == null
      ? null
      : '${fonte.nome} torna disponibile ${quandoRiprende(riprende, adesso)}.';
}

/// `null` se l'errore è un altro, o se la quota è già tornata.
DateTime? quotaEsauritaFino(Object? errore, DateTime adesso) =>
    switch (errore) {
      FonteOfferteException(:final riprendeAlle?)
          when riprendeAlle.isAfter(adesso) =>
        riprendeAlle,
      _ => null,
    };

/// Dice che la fonte non c'è più, se [errore] è quello.
String? avvisoChiusa(Object? errore) => switch (errore) {
  FonteChiusaException(:final fonte) =>
    '${fonte.nome} non è più disponibile in MyComicBrain.',
  _ => null,
};

/// Avvisa delle preferite eliminate perché la loro fonte si è chiusa (§37.8).
/// Da chiamare in `initState`: vale anche per un avviso arrivato mentre
/// nessuna schermata delle Offerte era aperta.
void ascoltaFonteChiusa(WidgetRef ref, BuildContext context) {
  ref.listenManual(fonteChiusaProvider, fireImmediately: true, (_, avviso) {
    if (avviso == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!context.mounted) return;
      final daMostrare = ref.read(fonteChiusaProvider.notifier).prendi();
      if (daMostrare == null) return;
      unawaited(
        showDialog<void>(
          context: context,
          builder: (context) => _AvvisoFonteChiusa(daMostrare),
        ),
      );
    });
  });
}

class _AvvisoFonteChiusa extends StatelessWidget {
  const _AvvisoFonteChiusa(this.avviso);

  final FonteChiusa avviso;

  @override
  Widget build(BuildContext context) {
    final (:fonte, :eliminate) = avviso;
    final quante = eliminate == 1
        ? "l'Offerta preferita di ${fonte.nome} è stata eliminata"
        : 'le $eliminate Offerte preferite di ${fonte.nome} sono state '
              'eliminate';
    return AlertDialog(
      title: Text('${fonte.nome} non è più disponibile'),
      content: Text(
        'MyComicBrain non può più mostrare gli annunci di ${fonte.nome}. '
        'Come chiedono i suoi termini, $quante.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Ho capito'),
        ),
      ],
    );
  }
}

/// Al posto dei riquadri, quando tutte le fonti dicono la stessa cosa.
class MessaggioFonti extends StatelessWidget {
  const MessaggioFonti({
    required this.titolo,
    this.righe = const [],
    this.onRiprova,
    super.key,
  });

  final String titolo;
  final List<String> righe;

  /// `null` se riprovare non serve.
  final VoidCallback? onRiprova;

  @override
  Widget build(BuildContext context) {
    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titolo,
            style: AppTypography.labelLarge.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          for (final riga in righe)
            Text(
              riga,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          if (onRiprova != null)
            TextButton(onPressed: onRiprova, child: const Text('Riprova')),
        ],
      ),
    );
  }
}

class CercaAncheSu extends StatelessWidget {
  const CercaAncheSu({
    required this.inPrimoPiano,
    required this.onApri,
    super.key,
  });

  /// Quando non c'è nessuna Offerta da mostrare.
  final bool inPrimoPiano;
  final ValueChanged<SitoSenzaApi> onApri;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Cerca anche su',
          style: inPrimoPiano
              ? AppTypography.titleMedium.copyWith(color: AppColors.textPrimary)
              : AppTypography.labelMedium.copyWith(color: AppColors.textMuted),
        ),
        const SizedBox(height: AppSpacing.xs),
        Row(
          children: [
            for (final sito in SitoSenzaApi.values) ...[
              if (sito.index > 0) const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: inPrimoPiano
                    ? FilledButton.icon(
                        onPressed: () => onApri(sito),
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: Text(sito.nome),
                      )
                    : OutlinedButton.icon(
                        onPressed: () => onApri(sito),
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: Text(sito.nome),
                      ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
