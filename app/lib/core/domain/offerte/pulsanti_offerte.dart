import 'package:flutter/foundation.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

/// Una ricerca di Offerte pronta in un Messaggio dell'Assistente (§37.2):
/// solo ciò che serve a rifarla, mai qualcosa di un annuncio.
@immutable
class RicercaPronta {
  const RicercaPronta({
    required this.titolo,
    this.numero,
    this.lingua,
    this.edizioneId,
    this.serieId,
  });

  factory RicercaPronta.da(FumettoCercato cercato) => RicercaPronta(
    titolo: cercato.titolo,
    numero: cercato.numero,
    lingua: cercato.lingua,
    edizioneId: cercato.edizioneId,
    serieId: cercato.serieId,
  );

  factory RicercaPronta.fromJson(Map<String, dynamic> json) => RicercaPronta(
    titolo: json['titolo'] as String,
    numero: json['numero'] as String?,
    lingua: LinguaFumetto.values.asNameMap()[json['lingua']],
    edizioneId: json['edizione_id'] as String?,
    serieId: json['serie_id'] as String?,
  );

  final String titolo;
  final String? numero;
  final LinguaFumetto? lingua;
  final String? edizioneId;
  final String? serieId;

  /// "Dylan Dog 100 · Italiano"
  String get etichetta => [
    [titolo, ?numero].join(' '),
    ?lingua?.etichetta,
  ].join(' · ');

  Map<String, Object?> toJson() => {
    'titolo': titolo,
    'numero': ?numero,
    'lingua': ?lingua?.name,
    'edizione_id': ?edizioneId,
    'serie_id': ?serieId,
  };

  Object get _chiave => (titolo, numero, lingua, edizioneId, serieId);

  @override
  bool operator ==(Object other) =>
      other is RicercaPronta && other._chiave == _chiave;

  @override
  int get hashCode => _chiave.hashCode;
}

/// I pulsanti sotto un Messaggio dell'Assistente (§37.2). [altriInSerieId] è
/// la Serie di "Apri la Serie", presente solo se le ricerche chieste erano
/// più di [massimo].
@immutable
class PulsantiOfferte {
  const PulsantiOfferte(this.ricerche, {this.altriInSerieId});

  factory PulsantiOfferte.fromJson(Map<String, dynamic> json) =>
      PulsantiOfferte([
        for (final r in json['ricerche'] as List)
          RicercaPronta.fromJson(r as Map<String, dynamic>),
      ], altriInSerieId: json['serie_id'] as String?);

  static const massimo = 5;

  final List<RicercaPronta> ricerche;
  final String? altriInSerieId;

  Map<String, Object?> toJson() => {
    'ricerche': [for (final r in ricerche) r.toJson()],
    'serie_id': ?altriInSerieId,
  };
}
