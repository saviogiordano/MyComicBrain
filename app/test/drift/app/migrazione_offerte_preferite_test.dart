import 'package:drift/drift.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mycomicbrain/core/data/database.dart';

import 'generated/schema.dart';

/// Migrazione 20 → 21 (§37.7): le Offerte preferite. Una Replica già
/// sincronizzata rilegge tutto, perché il suo cursore è già oltre quelle
/// salvate da altri device.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  test(
    'una Replica riparte dall’inizio, senza un nuovo primo download',
    () async {
      final verifier = SchemaVerifier(GeneratedHelper());
      final schema = await verifier.schemaAt(20);
      schema.rawDatabase.execute('''
      insert into stato_sincronizzazione (id, cursore, ultima)
        values (1, '700', '2026-10-01T10:00:00.000');
    ''');
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);
      await verifier.migrateAndValidate(db, 21);

      final stato = await db.select(db.statoSincronizzazioneTable).getSingle();
      expect(stato.cursore, '0');
    },
  );
}
