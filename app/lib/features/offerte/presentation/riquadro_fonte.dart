import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mycomicbrain/core/data/providers.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';
import 'package:mycomicbrain/core/domain/offerte/risultati_fonte.dart';
import 'package:mycomicbrain/features/offerte/application/offerte_providers.dart';
import 'package:mycomicbrain/features/offerte/presentation/formato_prezzo.dart';

/// Il riquadro di una fonte (§37.5): chiuso mostra solo la migliore, il
/// resto a richiesta.
class RiquadroFonte extends ConsumerStatefulWidget {
  const RiquadroFonte({
    required this.fonte,
    required this.cercato,
    required this.filtri,
    required this.onApri,
    super.key,
  });

  final FonteOfferte fonte;
  final FumettoCercato cercato;
  final FiltriOfferte filtri;
  final ValueChanged<Annuncio> onApri;

  @override
  ConsumerState<RiquadroFonte> createState() => _RiquadroFonteState();
}

class _RiquadroFonteState extends ConsumerState<RiquadroFonte> {
  bool _aperto = false;
  bool _scartatiAperti = false;

  @override
  Widget build(BuildContext context) {
    final provider = rispostaFonteProvider((
      cercato: widget.cercato,
      fonte: widget.fonte,
    ));
    final risposta = ref.watch(provider);

    return AppCard(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.fonte.nome,
            style: AppTypography.titleMedium.copyWith(
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          ...risposta.when(
            // Anche "Aggiorna" e "Riprova" mostrano il caricamento: un
            // prezzo vecchio non deve sembrare appena riletto.
            skipLoadingOnRefresh: false,
            loading: () => [_Caricamento(fonte: widget.fonte)],
            error: (_, _) => [
              _Guasto(
                fonte: widget.fonte,
                onRiprova: () => ref.invalidate(provider),
              ),
            ],
            data: (dati) => _contenuto(
              RisultatiFonte.componi(
                fonte: widget.fonte,
                annunci: dati.annunci,
                tassi: dati.tassi,
                filtri: widget.filtri,
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _contenuto(RisultatiFonte risultati) {
    final migliore = risultati.migliore;
    final altre = [
      for (final o in risultati.offerte)
        if (!identical(o, migliore)) o,
    ];
    final dubbie = risultati.daVerificare;
    final nAltre = altre.length + dubbie.length;
    final senzaPaese = [
      ...risultati.offerte,
      ...dubbie,
    ].any((o) => o.inUe == null);

    return [
      if (senzaPaese) ...[
        const _Avviso('Paese del venditore non indicato: possibili dazi e IVA'),
        const SizedBox(height: AppSpacing.xs),
      ],
      if (risultati.offerte.isEmpty) _vuoto(risultati),
      if (migliore == null && risultati.offerte.isNotEmpty)
        Text(
          'Nessuna ha un totale certo in euro: non indico la migliore.',
          style: AppTypography.bodyMedium.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      if (migliore != null)
        _Migliore(
          offerta: migliore,
          onApri: () => _apri(migliore),
          salvata: _salvata(migliore),
          onSalva: () => _cambiaPreferita(migliore),
        ),
      if (nAltre > 0) ...[
        const SizedBox(height: AppSpacing.xs),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() => _aperto = !_aperto),
            child: Text(
              _aperto
                  ? 'Chiudi'
                  : _vediAltre(
                      altre: altre.length,
                      dubbie: dubbie.length,
                      conMigliore: migliore != null,
                    ),
            ),
          ),
        ),
        if (_aperto) ...[
          for (final o in altre) _riga(o),
          if (dubbie.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Da verificare',
              style: AppTypography.labelLarge.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            for (final o in dubbie) _riga(o),
          ],
        ],
      ],
      // Senza altre Offerte gli scartati si vedono subito.
      if (risultati.scartati.isNotEmpty && (_aperto || nAltre == 0))
        ..._scartati(risultati.scartati),
    ];
  }

  Widget _riga(Offerta offerta) => _RigaOfferta(
    offerta: offerta,
    onApri: () => _apri(offerta),
    salvata: _salvata(offerta),
    onSalva: () => _cambiaPreferita(offerta),
  );

  void _apri(Offerta offerta) => widget.onApri(offerta.annuncio);

  bool _salvata(Offerta offerta) =>
      ref
          .watch(annunciSalvatiProvider)
          .valueOrNull
          ?.contains(offerta.annuncio.chiave) ??
      false;

  void _cambiaPreferita(Offerta offerta) {
    final preferite = ref.read(offertePreferiteRepositoryProvider);
    final salvate = ref.read(annunciSalvatiProvider).valueOrNull;
    // Finché non si sa se è già salvata, un tocco potrebbe fare il contrario.
    if (salvate == null) return;
    unawaited(
      salvate.contains(offerta.annuncio.chiave)
          ? preferite.elimina(offerta.annuncio.chiave)
          : preferite.salva(widget.cercato, offerta.valutato),
    );
  }

  String _vediAltre({
    required int altre,
    required int dubbie,
    required bool conMigliore,
  }) {
    if (altre == 0) return 'Vedi $dubbie da verificare';
    final inizio = conMigliore
        ? 'Vedi altre $altre'
        : altre == 1
        ? 'Vedi 1 Offerta'
        : 'Vedi $altre Offerte';
    return dubbie == 0 ? inizio : '$inizio, $dubbie da verificare';
  }

  Widget _vuoto(RisultatiFonte risultati) {
    final nascoste = risultati.nascoste;
    final String testo;
    if (nascoste > 0) {
      final conteggio = nascoste == 1 ? '1 Offerta' : '$nascoste Offerte';
      final perche =
          widget.filtri.soloUe && widget.fonte == FonteOfferte.shopify
          ? ': Shopify non indica il paese del venditore'
          : '';
      testo = 'I filtri nascondono $conteggio$perche.';
    } else if (risultati.scartati.isEmpty && risultati.daVerificare.isEmpty) {
      testo = 'Nessuna Offerta trovata.';
    } else {
      testo = 'Nessuna Offerta corrisponde a ${widget.cercato.testoEbay}.';
    }
    return Text(
      testo,
      style: AppTypography.bodyMedium.copyWith(color: AppColors.textSecondary),
    );
  }

  List<Widget> _scartati(List<AnnuncioValutato> scartati) {
    final n = scartati.length;
    final quali = n == 1 ? '1 annuncio scartato' : '$n annunci scartati';
    return [
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => setState(() => _scartatiAperti = !_scartatiAperti),
          child: Text('${_scartatiAperti ? 'Nascondi' : 'Mostra'} $quali'),
        ),
      ),
      if (_scartatiAperti)
        for (final s in scartati)
          _RigaScartato(
            valutato: s,
            onApri: () => widget.onApri(s.annuncio),
          ),
    ];
  }
}

class _Caricamento extends StatelessWidget {
  const _Caricamento({required this.fonte});

  final FonteOfferte fonte;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          'Cerco su ${fonte.nome}…',
          style: AppTypography.bodyMedium.copyWith(color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _Guasto extends StatelessWidget {
  const _Guasto({required this.fonte, required this.onRiprova});

  final FonteOfferte fonte;
  final VoidCallback onRiprova;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _Avviso(
            '${fonte.nome} non ha risposto: potrebbero esserci altre Offerte.',
          ),
        ),
        TextButton(onPressed: onRiprova, child: const Text('Riprova')),
      ],
    );
  }
}

class _Avviso extends StatelessWidget {
  const _Avviso(this.testo);

  final String testo;

  @override
  Widget build(BuildContext context) => Text(
    testo,
    style: AppTypography.bodySmall.copyWith(color: AppColors.amber),
  );
}

/// La migliore della fonte, con i pulsanti scritti per esteso.
class _Migliore extends StatelessWidget {
  const _Migliore({
    required this.offerta,
    required this.onApri,
    required this.salvata,
    required this.onSalva,
  });

  final Offerta offerta;
  final VoidCallback onApri;
  final bool salvata;
  final VoidCallback onSalva;

  @override
  Widget build(BuildContext context) {
    final annuncio = offerta.annuncio;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Immagine(url: annuncio.immagine, larghezza: 84),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'La migliore',
                    style: AppTypography.labelMedium.copyWith(
                      color: AppColors.accent,
                    ),
                  ),
                  Text(
                    importoPrincipale(offerta),
                    style: AppTypography.titleLarge.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  _Spedizione(offerta: offerta),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    annuncio.titolo,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  _Venditore(annuncio: annuncio),
                  _Etichette(offerta: offerta),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        FilledButton.icon(
          onPressed: onApri,
          icon: const Icon(Icons.open_in_new, size: 18),
          label: Text('Apri su ${annuncio.fonte.nome}'),
        ),
        const SizedBox(height: AppSpacing.xs),
        OutlinedButton.icon(
          onPressed: onSalva,
          icon: Icon(
            salvata ? Icons.favorite : Icons.favorite_border,
            size: 18,
            color: salvata ? AppColors.accent : null,
          ),
          label: Text(salvata ? 'Salvata' : 'Salva'),
        ),
      ],
    );
  }
}

class _RigaOfferta extends StatelessWidget {
  const _RigaOfferta({
    required this.offerta,
    required this.onApri,
    required this.salvata,
    required this.onSalva,
  });

  final Offerta offerta;
  final VoidCallback onApri;
  final bool salvata;
  final VoidCallback onSalva;

  @override
  Widget build(BuildContext context) {
    final annuncio = offerta.annuncio;
    return InkWell(
      onTap: onApri,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Immagine(url: annuncio.immagine, larghezza: 44),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    importoPrincipale(offerta),
                    style: AppTypography.labelLarge.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  _Spedizione(offerta: offerta),
                  Text(
                    annuncio.titolo,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTypography.bodyMedium.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                  _Venditore(annuncio: annuncio),
                  _Etichette(offerta: offerta),
                ],
              ),
            ),
            IconButton(
              onPressed: onSalva,
              tooltip: salvata ? 'Togli dalle preferite' : 'Salva',
              icon: Icon(
                salvata ? Icons.favorite : Icons.favorite_border,
                color: salvata ? AppColors.accent : AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RigaScartato extends StatelessWidget {
  const _RigaScartato({required this.valutato, required this.onApri});

  final AnnuncioValutato valutato;
  final VoidCallback onApri;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onApri,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              valutato.annuncio.titolo,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            Text(
              [
                for (final m in valutato.corrispondenza.motivi) m.testo,
              ].join(' · '),
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Spedizione extends StatelessWidget {
  const _Spedizione({required this.offerta});

  final Offerta offerta;

  @override
  Widget build(BuildContext context) {
    final dettaglio = dettaglioSpedizione(offerta);
    if (dettaglio == null) return const _Avviso('+ spedizione da verificare');
    return Text(
      dettaglio,
      style: AppTypography.bodySmall.copyWith(color: AppColors.textMuted),
    );
  }
}

class _Venditore extends StatelessWidget {
  const _Venditore({required this.annuncio});

  final Annuncio annuncio;

  @override
  Widget build(BuildContext context) => Text(
    [?annuncio.venditore, ?annuncio.paese, ?annuncio.condizione].join(' · '),
    style: AppTypography.bodySmall.copyWith(color: AppColors.textMuted),
  );
}

class _Etichette extends StatelessWidget {
  const _Etichette({required this.offerta});

  final Offerta offerta;

  @override
  Widget build(BuildContext context) {
    final annuncio = offerta.annuncio;
    final corrispondenza = offerta.corrispondenza;
    final originale = formattaImporto(annuncio.prezzo, annuncio.valuta);
    final note = [
      if (corrispondenza.variant) 'Variant',
      if (corrispondenza.linguaNonDichiarata) 'Lingua non dichiarata',
      if (offerta.convertita && offerta.prezzoEur != null)
        'Prezzo originale $originale',
    ];
    final avvisi = [
      if (corrispondenza.esito == EsitoCorrispondenza.daVerificare)
        for (final m in corrispondenza.motivi) m.testo,
      if (offerta.inUe == false) 'Da fuori UE: possibili dazi e IVA',
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final avviso in avvisi) _Avviso(avviso),
        if (note.isNotEmpty)
          Text(
            note.join(' · '),
            style: AppTypography.bodySmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
      ],
    );
  }
}

class _Immagine extends StatelessWidget {
  const _Immagine({required this.url, required this.larghezza});

  final Uri? url;
  final double larghezza;

  @override
  Widget build(BuildContext context) {
    final segnaposto = ColoredBox(
      color: AppColors.overlayCardHover,
      child: Icon(
        Icons.menu_book_outlined,
        size: larghezza / 2.5,
        color: AppColors.textMuted,
      ),
    );
    final url = this.url;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: AppRadii.xsRadius,
        child: SizedBox(
          width: larghezza,
          height: larghezza * 1.45,
          child: url == null
              ? segnaposto
              : Image.network(
                  '$url',
                  fit: BoxFit.cover,
                  cacheWidth:
                      (larghezza * MediaQuery.devicePixelRatioOf(context))
                          .round(),
                  errorBuilder: (_, _, _) => segnaposto,
                ),
        ),
      ),
    );
  }
}
