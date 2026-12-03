// Each stock entry (batch) can name the supplier it was bought from. The
// shop's parties sync down from the server (read-only), so the supplier list
// works offline.
import 'package:flutter_test/flutter_test.dart';
import 'package:medikabiz/data/db/database_helper.dart';
import 'package:medikabiz/data/models/medicine.dart';
import 'package:medikabiz/data/repositories/medicine_repository.dart';
import 'package:medikabiz/services/api_client.dart';
import 'package:medikabiz/sync/sync_engine.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:uuid/uuid.dart';

typedef _Reply = ({int status, Map<String, dynamic>? body});

/// A server with two suppliers, a customer and a deleted supplier, and one
/// batch from another device that names its supplier.
class _Server extends ApiClient {
  final List<Map<String, Object?>> pushed = <Map<String, Object?>>[];

  @override
  Future<_Reply> currentShop(String token) async =>
      (status: 200, body: <String, dynamic>{'has_data': true});

  @override
  Future<_Reply> syncPush(String token,
      {required String deviceId,
      required List<Map<String, Object?>> mutations,
      String? platform}) async {
    pushed.addAll(mutations);
    return (
      status: 200,
      body: <String, dynamic>{
        'results': <Map<String, Object?>>[
          for (final Map<String, Object?> _ in mutations)
            <String, Object?>{'status': 'ok', 'version': 1},
        ],
      },
    );
  }

  @override
  Future<_Reply> syncPull(String token,
      {required int since, required String deviceId, int limit = 500}) async {
    if (since > 0) {
      return (status: 200, body: <String, dynamic>{'changes': <String, dynamic>{}, 'next': since});
    }
    Map<String, Object?> party(String id, String type, String name, {bool deleted = false}) =>
        <String, Object?>{'id': id, 'type': type, 'name': name, 'version': 1,
          'deleted_at': deleted ? '2026-11-01T00:00:00Z' : null};
    return (
      status: 200,
      body: <String, dynamic>{
        'changes': <String, dynamic>{
          'parties': <Map<String, Object?>>[
            party('s-2', 'supplier', 'Shree Pharma'),
            party('s-1', 'both', 'Agarwal Distributors'),
            party('c-1', 'customer', 'Ramesh Kumar'),
            party('s-9', 'supplier', 'Gone Traders', deleted: true),
          ],
          'products': <Map<String, Object?>>[
            <String, Object?>{'id': 'p-1', 'name': 'Dolo 650', 'unit': 'Strips', 'schedule': 'H1', 'edit_version': 3},
          ],
          'batches': <Map<String, Object?>>[
            <String, Object?>{'id': 'b-1', 'product_id': 'p-1', 'party_id': 's-2', 'batch_no': 'D1',
              'expiry_date': '2027-10-31', 'mrp_paise': 3000, 'qty_units': 5, 'edit_version': 4},
          ],
        },
        'next': 10,
      },
    );
  }
}

void main() {
  sqfliteFfiInit();
  final DatabaseFactory factory = databaseFactoryFfi;
  late String path;
  late DatabaseHelper helper;
  late MedicineRepository repo;

  setUp(() async {
    path = '${await factory.getDatabasesPath()}/supplier_${const Uuid().v4()}.db';
    helper = DatabaseHelper.at(factory, path);
    repo = MedicineRepository(helper);
  });

  tearDown(() async {
    await helper.close();
    await factory.deleteDatabase(path);
  });

  Medicine med({String? supplierId}) {
    final DateTime now = DateTime.now();
    return Medicine(
      id: const Uuid().v4(),
      name: 'Azithral 500',
      batchNo: 'AZ9',
      quantity: 10,
      expiryDate: DateTime(2028, 3, 31),
      createdAt: now,
      updatedAt: now,
      supplierId: supplierId,
    );
  }

  test('an installed app (database version 1) keeps its stock and gains suppliers', () async {
    final Database old = await factory.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (Database db, int _) async {
            await db.execute('CREATE TABLE batches (id TEXT PRIMARY KEY, product_id TEXT NOT NULL, '
                'batch_no TEXT, expiry_date INTEGER NOT NULL, mfg_date INTEGER, '
                'mrp_paise INTEGER NOT NULL DEFAULT 0, purchase_rate_paise INTEGER NOT NULL DEFAULT 0, '
                'server_qty_units INTEGER NOT NULL DEFAULT 0, version INTEGER NOT NULL DEFAULT 0, '
                'created_at INTEGER NOT NULL, updated_at INTEGER NOT NULL, is_deleted INTEGER NOT NULL DEFAULT 0)');
            await db.insert('batches', <String, Object?>{'id': 'b-old', 'product_id': 'p', 'expiry_date': 0,
              'created_at': 0, 'updated_at': 0});
            await db.execute('CREATE TABLE products (id TEXT PRIMARY KEY, name TEXT NOT NULL)');
            await db.insert('products', <String, Object?>{'id': 'p', 'name': 'Alprax'});
          },
        ));
    await old.close();

    final Database db = await helper.database;
    expect(await db.getVersion(), DatabaseHelper.version);
    final List<Map<String, Object?>> rows = await db.query('batches');
    expect(rows.single['id'], 'b-old');
    expect(rows.single.containsKey('party_id'), isTrue);
    expect(rows.single['party_id'], isNull);
    expect(await db.query('parties'), isEmpty);
    // Version 3: a medicine's prescription schedule.
    expect((await db.query('products')).single, <String, Object?>{'id': 'p', 'name': 'Alprax', 'schedule': null});
  });

  test('suppliers come down with the stock; a new batch sends its supplier', () async {
    final _Server server = _Server();
    final SyncEngine sync = SyncEngine(
      tokenProvider: () => 'tok',
      userKeyProvider: () => '7',
      api: server,
      db: helper,
      deviceId: () async => 'phone-1',
    );
    await sync.syncNow();

    // Suppliers (and "both"), not customers or deleted ones, by name.
    expect((await repo.suppliers()).map((({String id, String name}) s) => s.name),
        <String>['Agarwal Distributors', 'Shree Pharma']);
    // The other device's batch shows its supplier.
    final Medicine theirs = (await repo.getById('b-1'))!;
    expect(<Object?>[theirs.supplierId, theirs.supplierName], <Object?>['s-2', 'Shree Pharma']);
    expect(theirs.schedule, 'H1', reason: "the medicine's schedule syncs too");

    // A batch added here sends its supplier, and shows the name offline.
    final Medicine mine = med(supplierId: 's-1').copyWith(schedule: 'X');
    await repo.insert(mine);
    expect((await repo.getById(mine.id))!.supplierName, 'Agarwal Distributors');
    await sync.syncNow();
    final Map<String, Object?> sent = server.pushed
        .firstWhere((Map<String, Object?> m) => m['table'] == 'batches' && m['id'] == mine.id);
    expect((sent['data']! as Map<String, Object?>)['party_id'], 's-1');
    final Map<String, Object?> product = server.pushed.firstWhere((Map<String, Object?> m) =>
        m['table'] == 'products' && (m['data']! as Map<String, Object?>)['name'] == 'Azithral 500');
    expect((product['data']! as Map<String, Object?>)['schedule'], 'X');

    // Changed to no supplier: sent as null.
    await repo.update((await repo.getById(mine.id))!.copyWith(clearSupplier: true));
    await sync.syncNow();
    final Map<String, Object?> cleared = server.pushed
        .lastWhere((Map<String, Object?> m) => m['table'] == 'batches' && m['id'] == mine.id);
    expect((cleared['data']! as Map<String, Object?>).containsKey('party_id'), isTrue);
    expect((cleared['data']! as Map<String, Object?>)['party_id'], isNull);
  });

  test('a supplier added on this device is kept before the next sync', () async {
    await repo.rememberParty(id: 's-new', type: 'supplier', name: 'Bharat Medicos');
    expect((await repo.suppliers()).single, (id: 's-new', name: 'Bharat Medicos'));
  });
}
