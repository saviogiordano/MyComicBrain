import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:mycomicbrain/core/auth/auth_config.dart';
import 'package:mycomicbrain/core/data/offerte/fonte_offerte_client.dart';
import 'package:mycomicbrain/core/domain/offerte/annuncio.dart';
import 'package:mycomicbrain/core/domain/offerte/fumetto_cercato.dart';

final Uri _endpoint = Uri.parse(
  '${AuthConfig.supabaseUrl}/functions/v1/offerte-ebay',
);

/// Quanti annunci si rileggono insieme: ciascuno è una chiamata.
const _rilettureInsieme = 4;

/// eBay (§37.1), attraverso la Edge Function che ne custodisce la chiave
/// (ADR-0009). È una semplice chiamata HTTP e non passa dal client Supabase:
/// deve funzionare senza account e con `CLOUD_ENABLED=false`.
class EbayClient implements FonteOfferteClient {
  EbayClient({http.Client? httpClient})
    : _httpClient = httpClient ?? http.Client();

  final http.Client _httpClient;

  @override
  FonteOfferte get fonte => FonteOfferte.ebay;

  @override
  Future<List<Annuncio>> cerca(FumettoCercato cercato) async {
    final isbn = cercato.isbn;
    final trovati = await Future.wait([
      _cerca({'testo': cercato.testoEbay}),
      if (isbn != null) _cercaIsbn(isbn),
    ]);
    final visti = <String>{};
    return [
      for (final a in trovati.expand((annunci) => annunci))
        if (visti.add(a.id)) a,
    ];
  }

  /// In aggiunta al testo: eBay non ritrova per codice tutti gli annunci che
  /// lo riportano. Se fallisce valgono comunque quelli trovati per testo.
  Future<List<Annuncio>> _cercaIsbn(String isbn) async {
    try {
      return await _cerca({'isbn': isbn});
    } on FonteOfferteException catch (e) {
      debugPrint('[Offerte] ricerca per ISBN: $e');
      return const [];
    }
  }

  Future<List<Annuncio>> _cerca(Map<String, String> criterio) async {
    final risposta = await _chiama({'operazione': 'cerca', ...criterio});
    if (_corpo(risposta) case {'annunci': final List<dynamic> annunci}) {
      return [for (final a in annunci) ?_annuncio(a)];
    }
    throw _errore('risposta in un formato inatteso');
  }

  @override
  Future<Map<String, AnnuncioRiletto>> rileggi(List<String> ids) async {
    final riletti = <String, AnnuncioRiletto>{};
    final daLeggere = ids.iterator;
    FonteOfferteException? guasto;
    var fermo = false;

    Future<void> leggi() async {
      while (!fermo && daLeggere.moveNext()) {
        final id = daLeggere.current;
        try {
          final riletto = await _rileggi(id);
          if (riletto != null) riletti[id] = riletto;
        } on FonteChiusaException catch (e) {
          fermo = true;
          guasto = e;
        } on _GuastoGenerale catch (e) {
          // Quota finita, eBay spento, rete assente: vale per tutti.
          fermo = true;
          if (guasto is! FonteChiusaException) guasto = e;
        } on FonteOfferteException catch (e) {
          guasto ??= e;
        }
      }
    }

    await Future.wait([
      for (var i = 0; i < _rilettureInsieme; i++) leggi(),
    ]);
    if (guasto case final e?
        when riletti.isEmpty || e is FonteChiusaException) {
      throw e;
    }
    return riletti;
  }

  /// `null` se eBay ha risposto senza dati da mostrare.
  Future<AnnuncioRiletto?> _rileggi(String id) async {
    final risposta = await _chiama({'operazione': 'ricontrolla', 'id': id});
    final corpo = _corpo(risposta);
    final stato = corpo['stato'];
    if (stato == 'finito') return const AnnuncioFinito();
    if (stato != 'disponibile' && stato != 'esaurito') {
      throw _errore('stato inatteso');
    }
    final annuncio = _annuncio(corpo['annuncio']);
    return annuncio == null
        ? null
        : AnnuncioTrovato(annuncio, disponibile: stato == 'disponibile');
  }

  Future<http.Response> _chiama(Map<String, String> richiesta) async {
    final http.Response risposta;
    try {
      risposta = await _httpClient
          .post(
            _endpoint,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(richiesta),
          )
          .timeout(timeoutFonteOfferte);
    } on Object catch (e) {
      throw _GuastoGenerale('chiamata non riuscita (${e.runtimeType})');
    }
    if (risposta.statusCode == 200) return risposta;

    final Map<String, dynamic> corpo;
    try {
      corpo = _corpo(risposta);
    } on FonteOfferteException {
      throw _GuastoGenerale('HTTP ${risposta.statusCode}');
    }
    final codice = corpo['errore'];
    if (codice == 'fonte_chiusa') throw FonteChiusaException(fonte);
    final messaggio = 'HTTP ${risposta.statusCode}, $codice';
    // Solo questi possono riguardare un singolo annuncio.
    throw codice == 'errore_ebay' || codice == 'richiesta_non_valida'
        ? _errore(messaggio)
        : _GuastoGenerale(
            messaggio,
            riprendeAlle: switch (corpo['riprende_alle']) {
              final String ora => DateTime.tryParse(ora),
              _ => null,
            },
            attesa: switch (corpo['riprova_tra']) {
              final num secondi => Duration(seconds: secondi.ceil()),
              _ => null,
            },
          );
  }

  Map<String, dynamic> _corpo(http.Response risposta) {
    try {
      return jsonDecode(utf8.decode(risposta.bodyBytes))
          as Map<String, dynamic>;
    } on Object {
      throw _errore('risposta in un formato inatteso');
    }
  }

  /// `null` se mancano i dati per mostrarlo: un annuncio malformato non deve
  /// far perdere gli altri.
  Annuncio? _annuncio(Object? json) {
    try {
      final dati = json! as Map<String, dynamic>;
      final link = Uri.parse(dati['link'] as String);
      if (link.scheme != 'https') return null;
      final immagine = dati['immagine'] as String?;
      return Annuncio(
        fonte: fonte,
        id: dati['id'] as String,
        link: link,
        titolo: dati['titolo'] as String,
        prezzo: (dati['prezzo'] as num).toDouble(),
        valuta: dati['valuta'] as String,
        spedizione: (dati['spedizione'] as num?)?.toDouble(),
        valutaSpedizione: dati['valuta_spedizione'] as String?,
        immagine: immagine == null ? null : Uri.tryParse(immagine),
        venditore: dati['venditore'] as String?,
        paese: dati['paese'] as String?,
        condizione: dati['condizione'] as String?,
        statoArticolo: switch (dati['nuovo'] as bool?) {
          null => null,
          true => StatoArticolo.nuovo,
          false => StatoArticolo.usato,
        },
      );
    } on Object {
      return null;
    }
  }

  FonteOfferteException _errore(String messaggio) =>
      FonteOfferteException(fonte, messaggio);
}

/// Un guasto che riguarda tutta la fonte: inutile insistere con gli altri
/// annunci.
class _GuastoGenerale extends FonteOfferteException {
  const _GuastoGenerale(String messaggio, {super.riprendeAlle, super.attesa})
    : super(FonteOfferte.ebay, messaggio);
}
