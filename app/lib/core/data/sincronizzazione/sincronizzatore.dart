import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:mycomicbrain/core/data/database.dart';
import 'package:mycomicbrain/core/data/registro_modifiche.dart';
import 'package:mycomicbrain/core/data/sincronizzazione/canale_sincronizzazione.dart';
import 'package:mycomicbrain/core/data/sincronizzazione/conversione_righe.dart';
import 'package:mycomicbrain/core/data/sincronizzazione/descrizione_modifiche.dart';
import 'package:mycomicbrain/core/data/sincronizzazione/file_replica.dart';

/// Com'è andato un ciclo di Sincronizzazione.
class EsitoCiclo {
  const EsitoCiclo({
    required this.inviate,
    required this.ricevute,
    required this.scartate,
    this.titoli = const {},
    this.rifiutate = const [],
  });

  /// Le voci del registro accolte da `applica_modifiche`.
  final int inviate;

  /// I cambiamenti arrivati col pull, eliminazioni comprese.
  final int ricevute;

  /// Le righe con Modifiche in sospeso che sono state tolte dalla Replica
  /// perché eliminate altrove (o scartate dal server): l'avviso "modifica
  /// non salvata" della UI.
  final List<RigaReplicata> scartate;

  /// Il titolo delle [scartate] che lo hanno, letto prima di toglierle.
  final Map<RigaReplicata, String> titoli;

  /// Le voci che `applica_modifiche` ha appena rifiutato e che prima non
  /// erano Modifiche rifiutate: lo snackbar, una volta per rifiuto.
  final List<ModificaRifiutata> rifiutate;
}

/// Un ciclo di Sincronizzazione della Replica locale (ADR-0008): push del
/// registro delle Modifiche in sospeso con `applica_modifiche`, poi pull con
/// `cambiamenti_da`, applicato senza rigenerare Modifiche in sospeso. Il
/// primo pull (nessun cursore salvato) è il primo download. Prima di ogni
/// lotto del push carica i file in coda, così il server non riceve mai la
/// chiave di un file che Storage non ha; le cover arrivate col pull le
/// scarica [scaricaCover].
///
/// Un'operazione rifiutata dal server resta nel registro come Modifica
/// rifiutata (#225) e trattiene le voci successive della sua riga; si
/// ritenta quando cambia la versione dell'app, con [riprova], o si
/// abbandona con [scarta].
///
/// Non sa nulla di inneschi, rete e tentativi: li gestisce
/// `MotoreSincronizzazione`.
class Sincronizzatore {
  Sincronizzatore({
    required AppDatabase db,
    required CanaleSincronizzazione canale,
    required this.userId,
    required Future<Directory> Function() cartellaProfilo,
    required Future<String> Function() versioneApp,
    this.lottoPush = 200,
    this.paginaPull = 1000,
    DateTime Function()? ora,
  }) : _db = db,
       _canale = canale,
       _registro = RegistroModifiche(db),
       _descrizione = DescrizioneModifiche(db),
       _file = FileReplica(db: db, canale: canale, cartella: cartellaProfilo),
       _versioneApp = versioneApp,
       _ora = ora ?? DateTime.now;

  final AppDatabase _db;
  final CanaleSincronizzazione _canale;
  final RegistroModifiche _registro;
  final DescrizioneModifiche _descrizione;
  final FileReplica _file;
  final String userId;
  final int lottoPush;
  final int paginaPull;
  final DateTime Function() _ora;

  /// La versione dell'app (`1.4.0+12`): va a `applica_modifiche` e nel
  /// registro dei rifiuti, e decide quali Modifiche rifiutate ritentare.
  final Future<String> Function() _versioneApp;

  ConversioneRighe? _conversione;

  /// Dove è arrivata la Replica; null se non è ancora stata scaricata.
  Future<StatoSincronizzazioneReplica?> stato() =>
      _db.select(_db.statoSincronizzazioneTable).getSingleOrNull();

  /// Push e pull. [avanzamento] riceve quante righe sono arrivate finora,
  /// per il primo download. Un errore lascia la Replica e il registro come
  /// prima del lotto o della pagina che è fallita: il ciclo successivo
  /// riprende da lì.
  Future<EsitoCiclo> sincronizza({
    void Function(int ricevute)? avanzamento,
  }) async {
    final conversione = await _conversioneRighe();
    final scartate = <RigaReplicata, String?>{};
    final rifiutate = <String>{};
    final inviate = await _push(conversione, scartate, rifiutate);
    final ricevute = await _pull(conversione, scartate, avanzamento);
    return EsitoCiclo(
      inviate: inviate,
      ricevute: ricevute,
      rifiutate: rifiutate.isEmpty
          ? const []
          : await _descrizione.rifiutate(rifiutate),
      scartate: scartate.keys.toList(),
      titoli: {
        for (final MapEntry(:key, :value) in scartate.entries) key: ?value,
      },
    );
  }

  /// Scarica le cover della Replica che mancano sul device: dopo un ciclo,
  /// in background. [avanzamento] riceve quante ne sono arrivate su quante
  /// ne mancavano; [interrompi] lo ferma fra un gruppo di download e
  /// l'altro.
  Future<void> scaricaCover({
    void Function(int scaricate, int totale)? avanzamento,
    bool Function()? interrompi,
  }) async => _file.scaricaCover(
    await _conversioneRighe(),
    avanzamento: avanzamento,
    interrompi: interrompi,
  );

  /// Le Modifiche rifiutate, per la sezione "Non accettate dal server".
  Future<List<ModificaRifiutata>> rifiutate() => _descrizione.rifiutate();

  /// Come [rifiutate], aggiornate a ogni rifiuto, Riprova e Scarta.
  Stream<List<ModificaRifiutata>> watchRifiutate() =>
      _registro.watchRifiutate().asyncMap((_) => _descrizione.rifiutate());

  /// Riprova: la Modifica rifiutata [voce] torna nel push successivo.
  Future<void> riprova(String voce) => _registro.riprova(voce);

  /// Scarta: abbandona tutte le Modifiche in sospeso di [riga], rifiutate e
  /// no. Se Supabase ha la riga, la Replica torna come lì; altrimenti la
  /// riga esce dalla Replica con i suoi figli e le loro voci, come
  /// un'eliminazione arrivata dal server. Serve la rete.
  Future<void> scarta(RigaReplicata riga) async {
    final conversione = await _conversioneRighe();
    final remota = await _canale.riga(riga.tabella, riga.id);
    await _registro.senzaRegistro(() async {
      if (remota == null) {
        await _togliConFigli(riga);
        return;
      }
      await _registro.rimuoviRiga(riga);
      await _scrivi(
        conversione,
        riga.tabella,
        conversione.perLaReplica(riga.tabella, remota),
        const {},
        {},
      );
      final hlc = ((remota['hlc_campi'] as Map?)?.values ?? const [])
          .cast<String>()
          .fold<String?>(
            null,
            (massimo, h) =>
                massimo == null || h.compareTo(massimo) > 0 ? h : massimo,
          );
      if (hlc != null) await _registro.ricevi(hlc);
    });
  }

  Future<ConversioneRighe> _conversioneRighe() async =>
      _conversione ??= ConversioneRighe(
        _db,
        collectionId: await _canale.collectionId(),
        userId: userId,
      );

  // --- Push ----------------------------------------------------------------

  /// [scartate] raccoglie le righe scartate col loro titolo, [rifiutate] le
  /// voci appena diventate Modifiche rifiutate.
  ///
  /// Un lotto può contenere più voci della stessa riga: se il server ne
  /// rifiuta una, le successive dello stesso lotto possono essere già
  /// accolte. Trattenute sono solo quelle dei lotti seguenti (scelta di
  /// #228, per non spezzare i lotti).
  Future<int> _push(
    ConversioneRighe conversione,
    Map<RigaReplicata, String?> scartate,
    Set<String> rifiutate,
  ) async {
    final versione = await _versioneApp();
    var inviate = 0;
    while (true) {
      final lotto = (await _registro.daInviare(
        versione,
      )).take(lottoPush).toList();
      // Dopo aver letto il lotto: i trigger mettono in coda il file insieme
      // alla voce, quindi ogni file del lotto è già in coda.
      await _file.caricaInCoda(conversione, versioneApp: versione);
      if (lotto.isEmpty) return inviate;
      final ops = [
        for (final voce in lotto) ?_operazione(conversione, voce),
      ];
      final esito = ops.isEmpty
          ? (
              eliminate: const <RigaReplicata>[],
              rifiutate: const <OperazioneRifiutata>[],
            )
          : await _canale.applicaModifiche(ops, versioneApp: versione);
      final perId = {for (final v in lotto) v.id: v};
      final rifiutateQui = [
        for (final r in esito.rifiutate)
          if (perId.containsKey(r.id)) r,
      ];
      final idRifiutate = {for (final r in rifiutateQui) r.id};
      await _registro.senzaRegistro(() async {
        await _registro.rimuovi(
          perId.keys.where((id) => !idRifiutate.contains(id)),
        );
        await _registro.rifiuta(rifiutateQui, versione);
        for (final id in idRifiutate) {
          if (perId[id]!.rifiutataCodice == null) rifiutate.add(id);
        }
        for (final riga in esito.eliminate) {
          final scrittaQui = lotto.any(
            (v) =>
                v.tabella == riga.tabella &&
                v.riga == riga.id &&
                v.tipo != TipoVoceRegistro.eliminazione,
          );
          final titolo = (await _descrizione.titoli([riga]))[riga];
          final cera = await _togli(riga);
          if ((cera || scrittaQui) && _daSegnalare(riga)) {
            scartate[riga] = titolo;
          }
        }
      });
      inviate += lotto.length - idRifiutate.length;
    }
  }

  /// Un'Offerta preferita scartata non è lavoro perso: di solito lo stesso
  /// annuncio è già stato salvato da un altro device, e il pull lo riporta.
  static bool _daSegnalare(RigaReplicata riga) =>
      riga.tabella != 'offerte_preferite';

  /// L'operazione di `applica_modifiche` per [voce]; null per una modifica
  /// che tocca solo colonne che non vanno sul server.
  static Map<String, Object?>? _operazione(
    ConversioneRighe conversione,
    VoceRegistro voce,
  ) {
    final base = {'id': voce.id, 'tabella': voce.tabella, 'riga': voce.riga};
    if (voce.tipo == TipoVoceRegistro.eliminazione) {
      return {...base, 'elimina': true};
    }
    final valori = conversione.perIlServer(
      voce.tabella,
      (jsonDecode(voce.valori!) as Map).cast<String, Object?>(),
    );
    if (valori.isEmpty && voce.tipo == TipoVoceRegistro.modifica) return null;
    return {
      ...base,
      'valori': valori,
      'hlc': {for (final campo in valori.keys) campo: voce.hlc},
    };
  }

  // --- Pull ----------------------------------------------------------------

  Future<int> _pull(
    ConversioneRighe conversione,
    Map<RigaReplicata, String?> scartate,
    void Function(int ricevute)? avanzamento,
  ) async {
    // Tutte le pagine prima di scrivere: la Replica non resta mai a metà di
    // un pull, e un figlio arrivato prima del padre trova il padre.
    var cursore = (await stato())?.cursore;
    final cambiamenti = <Cambiamento>[];
    while (true) {
      final pagina = await _canale.cambiamentiDa(cursore, limite: paginaPull);
      cambiamenti.addAll(pagina.cambiamenti);
      cursore = pagina.cursore;
      avanzamento?.call(cambiamenti.length);
      if (!pagina.altre) break;
    }

    await _registro.senzaRegistro(() async {
      final inSospeso = _inSospeso(await _registro.voci());
      String? hlcMassimo;
      for (final c in cambiamenti) {
        final riga = (tabella: c.tabella, id: c.id);
        final sospese = inSospeso[riga];
        if (c.riga == null) {
          final modificataQui = sospese != null && !sospese.eliminata;
          final titolo = modificataQui
              ? (await _descrizione.titoli([riga]))[riga]
              : null;
          final cera = await _togli(riga);
          if (cera && modificataQui && _daSegnalare(riga)) {
            scartate[riga] = titolo;
          }
          inSospeso.remove(riga);
          continue;
        }
        // L'eliminazione fatta qui prevale: la porterà il prossimo push.
        if (sospese?.eliminata ?? false) continue;
        for (final hlc in (c.riga!['hlc_campi'] as Map?)?.values ?? const []) {
          if (hlcMassimo == null || (hlc as String).compareTo(hlcMassimo) > 0) {
            hlcMassimo = hlc as String;
          }
        }
        await _scrivi(
          conversione,
          c.tabella,
          conversione.perLaReplica(c.tabella, c.riga!),
          sospese?.campi ?? const {},
          inSospeso,
        );
      }
      await _db
          .into(_db.statoSincronizzazioneTable)
          .insertOnConflictUpdate(
            StatoSincronizzazioneTableCompanion.insert(
              id: const Value(1),
              cursore: cursore!,
              ultima: _ora().toUtc(),
            ),
          );
      if (hlcMassimo != null) await _registro.ricevi(hlcMassimo);
    });
    return cambiamenti.length;
  }

  /// Inserisce o aggiorna la riga arrivata dal server, tranne i campi con
  /// Modifiche in sospeso: il push successivo li porterà al server, che
  /// deciderà quale vince.
  Future<void> _scrivi(
    ConversioneRighe conversione,
    String tabella,
    Map<String, Object?> valori,
    Set<String> campiInSospeso,
    Map<RigaReplicata, _InSospeso> inSospeso,
  ) async {
    final id = valori['id']! as String;
    final info = conversione.tabella(tabella);
    final locale = await _db
        .customSelect(
          'SELECT * FROM "$tabella" WHERE id = ?',
          variables: [Variable(id)],
        )
        .getSingleOrNull();

    // Una cover della Replica può stare altrove (la cover presa da una
    // Scansione, un percorso assoluto di prima): se il server ha la chiave
    // dello stesso file, resta il percorso locale.
    for (final MapEntry(key: colonna, value: bucket)
        in (colonneImmagine[tabella] ?? const {}).entries) {
      final attuale = locale?.data[colonna] as String?;
      if (attuale != null &&
          valori[colonna] != null &&
          conversione.chiaveStorage(bucket, attuale) ==
              conversione.chiaveStorage(bucket, valori[colonna]! as String)) {
        valori[colonna] = attuale;
      }
    }

    // La stessa chiave naturale con un altro id (lo stesso collegamento o
    // Valore stimato creato anche qui): vince la riga del server, come in
    // `applica_modifiche`.
    for (final chiave in info.uniqueKeys) {
      final colonne = [for (final c in chiave) c.$name];
      if (colonne.any((c) => valori[c] == null)) continue;
      final doppioni = await _db
          .customSelect(
            'SELECT id FROM "$tabella" WHERE id <> ? AND '
            '${colonne.map((c) => '"$c" = ?').join(' AND ')}',
            variables: [
              Variable(id),
              for (final c in colonne) Variable(valori[c]),
            ],
          )
          .get();
      for (final doppione in doppioni) {
        final riga = (tabella: tabella, id: doppione.read<String>('id'));
        await _togli(riga);
        inSospeso.remove(riga);
      }
    }

    if (locale == null) {
      final colonne = valori.keys.toList();
      await _db.customInsert(
        'INSERT INTO "$tabella" (${colonne.map((c) => '"$c"').join(', ')}) '
        'VALUES (${List.filled(colonne.length, '?').join(', ')})',
        variables: [for (final c in colonne) Variable(valori[c])],
        updates: {info},
      );
      return;
    }
    final daScrivere = [
      for (final c in valori.keys)
        if (c != 'id' && !campiInSospeso.contains(c)) c,
    ];
    if (daScrivere.isEmpty) return;
    await _db.customUpdate(
      'UPDATE "$tabella" SET ${daScrivere.map((c) => '"$c" = ?').join(', ')} '
      'WHERE id = ?',
      variables: [
        for (final c in daScrivere) Variable(valori[c]),
        Variable(id),
      ],
      updates: {info},
      updateKind: UpdateKind.update,
    );
  }

  /// Toglie [riga] dalla Replica e dal registro. Dice se la riga c'era.
  Future<bool> _togli(RigaReplicata riga) async {
    final tolte = await _db.customUpdate(
      'DELETE FROM "${riga.tabella}" WHERE id = ?',
      variables: [Variable(riga.id)],
      updates: {
        _db.allTables.firstWhere((t) => t.actualTableName == riga.tabella),
      },
      updateKind: UpdateKind.delete,
    );
    await _registro.rimuoviRiga(riga);
    return tolte > 0;
  }

  /// Toglie [riga] e, prima, i suoi figli nella Replica, come le chiavi
  /// esterne di Supabase: a cascata, tranne i riferimenti a una Serie e
  /// quelli di un'Offerta preferita, che si staccano. Le chiavi esterne locali sono quelle di SQLite.
  Future<void> _togliConFigli(RigaReplicata riga) async {
    for (final (tabella, colonna) in await _riferimentiA(riga.tabella)) {
      if (riga.tabella == 'serie' || tabella == 'offerte_preferite') {
        // Anche nelle voci in sospeso, o il server le rifiuterebbe ancora per
        // un padre che non avrà mai. Quelle già rifiutate si ritentano.
        await _db.customUpdate(
          'UPDATE registro_modifiche SET '
          "valori = json_set(valori, '\$.$colonna', NULL), "
          'rifiutata_codice = NULL, rifiutata_messaggio = NULL, '
          'rifiutata_versione = NULL '
          "WHERE tabella = ? AND json_extract(valori, '\$.$colonna') = ?",
          variables: [Variable(tabella), Variable(riga.id)],
          updates: {_db.registroModificheTable},
          updateKind: UpdateKind.update,
        );
        await _db.customUpdate(
          'UPDATE "$tabella" SET "$colonna" = NULL WHERE "$colonna" = ?',
          variables: [Variable(riga.id)],
          updates: {
            _db.allTables.firstWhere((t) => t.actualTableName == tabella),
          },
          updateKind: UpdateKind.update,
        );
        continue;
      }
      final figli = await _db
          .customSelect(
            'SELECT id FROM "$tabella" WHERE "$colonna" = ?',
            variables: [Variable(riga.id)],
          )
          .map((r) => r.read<String>('id'))
          .get();
      for (final figlio in figli) {
        await _togliConFigli((tabella: tabella, id: figlio));
      }
    }
    await _togli(riga);
  }

  /// Le colonne delle tabelle replicate che fanno riferimento a [padre].
  Future<List<(String, String)>> _riferimentiA(String padre) async => [
    for (final tabella in RegistroModifiche.tabelleReplicate)
      for (final fk
          in await _db
              .customSelect('PRAGMA foreign_key_list("$tabella")')
              .get())
        if (fk.read<String>('table') == padre)
          (tabella, fk.read<String>('from')),
  ];

  static Map<RigaReplicata, _InSospeso> _inSospeso(List<VoceRegistro> voci) {
    final perRiga = <RigaReplicata, _InSospeso>{};
    for (final voce in voci) {
      final stato = perRiga.putIfAbsent(
        (tabella: voce.tabella, id: voce.riga),
        _InSospeso.new,
      );
      if (voce.tipo == TipoVoceRegistro.eliminazione) {
        stato.eliminata = true;
      } else {
        stato.campi.addAll((jsonDecode(voce.valori!) as Map).keys.cast());
      }
    }
    return perRiga;
  }
}

class _InSospeso {
  bool eliminata = false;
  final campi = <String>{};
}
