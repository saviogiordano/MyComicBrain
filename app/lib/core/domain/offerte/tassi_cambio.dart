/// Tassi di cambio del giorno: quante unità di ogni valuta vale un euro.
class TassiCambio {
  const TassiCambio(this._perEuro);

  final Map<String, double> _perEuro;

  /// [importo] in euro, o `null` se il cambio di [valuta] non è noto.
  double? inEuro(double importo, String valuta) {
    final codice = valuta.toUpperCase();
    if (codice == 'EUR') return importo;
    final tasso = _perEuro[codice];
    return tasso == null || tasso <= 0 ? null : importo / tasso;
  }
}
