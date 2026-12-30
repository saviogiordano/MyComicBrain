/// I siti di "Cerca anche su" (§37.1): si aprono con la ricerca già scritta,
/// l'app non ne legge gli annunci. Formati verificati sui siti il 30
/// dicembre 2026.
enum SitoSenzaApi {
  vinted('Vinted', 'www.vinted.it', '/catalog', 'search_text'),

  /// Tutto l'usato: i fumetti non stanno solo in "Libri e riviste".
  subito('Subito', 'www.subito.it', '/annunci-italia/vendita/usato/', 'q');

  const SitoSenzaApi(this.nome, this._host, this._percorso, this._parametro);

  final String nome;
  final String _host;
  final String _percorso;
  final String _parametro;

  Uri ricerca(String testo) => Uri.https(_host, _percorso, {_parametro: testo});
}
