/// Minuscole, senza accenti e con le varianti tipografiche ricondotte a una
/// sola: la forma su cui lavorano tutte le regole delle Offerte (§37.4).
/// Stacca anche il numero incollato a una parola ("Tex700").
String normalizzaTesto(String testo) {
  final buffer = StringBuffer();
  for (final c in testo.toLowerCase().split('')) {
    buffer.write(_sostituzioni[c] ?? c);
  }
  return buffer.toString().replaceAllMapped(
    RegExp(r'([a-z]{3,})(\d)'),
    (m) => '${m[1]} ${m[2]}',
  );
}

/// Le parole di un testo già passato da [normalizzaTesto].
List<String> paroleDi(String normalizzato) => [
  for (final m in RegExp('[a-z0-9]+').allMatches(normalizzato)) m[0]!,
];

const _sostituzioni = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', //
  'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ı': 'i', //
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', 'ō': 'o', //
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ū': 'u', //
  'ç': 'c', 'ñ': 'n', 'ş': 's', 'ğ': 'g', //
  '’': "'", '‘': "'", '`': "'", '–': '-', '—': '-', 'º': '°', //
  '\u00a0': ' ',
};
