import 'package:flutter/material.dart';
import 'package:mycomicbrain/core/design_system/design_system.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/corrispondenza.dart';
import 'package:mycomicbrain/core/domain/offerte/risultati_fonte.dart';
import 'package:mycomicbrain/features/offerte/presentation/formato_prezzo.dart';

class AvvisoOfferta extends StatelessWidget {
  const AvvisoOfferta(this.testo, {super.key});

  final String testo;

  @override
  Widget build(BuildContext context) => Text(
    testo,
    style: AppTypography.bodySmall.copyWith(color: AppColors.amber),
  );
}

class SpedizioneOfferta extends StatelessWidget {
  const SpedizioneOfferta({required this.offerta, super.key});

  final Offerta offerta;

  @override
  Widget build(BuildContext context) {
    final dettaglio = dettaglioSpedizione(offerta);
    if (dettaglio == null) {
      return const AvvisoOfferta('+ spedizione da verificare');
    }
    return Text(
      dettaglio,
      style: AppTypography.bodySmall.copyWith(color: AppColors.textMuted),
    );
  }
}

class VenditoreAnnuncio extends StatelessWidget {
  const VenditoreAnnuncio({required this.annuncio, super.key});

  final Annuncio annuncio;

  @override
  Widget build(BuildContext context) => Text(
    [?annuncio.venditore, ?annuncio.paese, ?annuncio.condizione].join(' · '),
    style: AppTypography.bodySmall.copyWith(color: AppColors.textMuted),
  );
}

class EtichetteOfferta extends StatelessWidget {
  const EtichetteOfferta({required this.offerta, super.key});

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
        for (final avviso in avvisi) AvvisoOfferta(avviso),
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

class ImmagineAnnuncio extends StatelessWidget {
  const ImmagineAnnuncio({
    required this.url,
    required this.larghezza,
    super.key,
  });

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
