import 'package:mycomicbrain/core/domain/offerte/risultati_fonte.dart';

/// "1.234,50 €", oppure "13,00 USD" per le altre valute.
String formattaImporto(double importo, String valuta) {
  final parti = importo.toStringAsFixed(2).split('.');
  final intero = parti[0].replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]}.',
  );
  return '$intero,${parti[1]} ${valuta == 'EUR' ? '€' : valuta}';
}

/// L'importo in evidenza: il totale se è noto, altrimenti il solo prezzo.
String importoPrincipale(Offerta offerta) {
  final euro = offerta.totaleEur ?? offerta.prezzoEur;
  if (euro == null) {
    return formattaImporto(offerta.annuncio.prezzo, offerta.annuncio.valuta);
  }
  final testo = formattaImporto(euro, 'EUR');
  return offerta.convertita ? 'circa $testo' : testo;
}

/// Di che cosa è fatto l'importo principale. `null` se la spedizione è
/// ignota: va detto come avviso, non come dettaglio.
String? dettaglioSpedizione(Offerta offerta) {
  final spedizione = offerta.annuncio.spedizione;
  if (spedizione == null) return null;
  if (spedizione == 0) return 'spedizione gratuita';
  final spedizioneEur = offerta.spedizioneEur;
  final prezzoEur = offerta.prezzoEur;
  if (prezzoEur != null && spedizioneEur != null) {
    return '${formattaImporto(prezzoEur, 'EUR')} + '
        '${formattaImporto(spedizioneEur, 'EUR')} di spedizione';
  }
  final valuta = offerta.annuncio.valutaSpedizione ?? offerta.annuncio.valuta;
  return '+ ${formattaImporto(spedizione, valuta)} di spedizione';
}
