/// La versione delle condizioni d'uso delle Offerte (§37.8). Si alza solo se
/// cambia la sostanza: chi aveva accettato la precedente deve riaccettare.
const versioneCondizioniOfferte = 1;

/// L'indirizzo del testo completo. `null` finché non è pubblicato: va
/// valorizzato prima del rilascio (#278, #279).
const String? urlCondizioniOfferte = null;

class AccettazioneCondizioni {
  const AccettazioneCondizioni({required this.versione, required this.data});

  static AccettazioneCondizioni? daTesto(String? testo) {
    final parti = testo?.split('|');
    if (parti == null || parti.length != 2) return null;
    final versione = int.tryParse(parti[0]);
    final data = DateTime.tryParse(parti[1]);
    if (versione == null || data == null) return null;
    return AccettazioneCondizioni(versione: versione, data: data);
  }

  final int versione;
  final DateTime data;

  String get comeTesto => '$versione|${data.toUtc().toIso8601String()}';
}
