import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rouzsean_pos/data/sqlite_database.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/utang/customer_controller.dart';
import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    env = await TestEnv.create();
  });

  tearDown(() async {
    await env.dispose();
  });

  test('utang charges and payments track balances and capital', () async {
    final customers = CustomerController.instance;
    final capital = CapitalController.instance;

    final nena = await customers.addCustomer('  Aling Nena  ', '0917 123 4567');
    expect(nena, isNotNull);
    expect(nena!.name, 'Aling Nena');
    expect(nena.phone, '0917 123 4567');
    expect(await customers.addCustomer('   ', ''), isNull);

    await customers.recordCharge(customerId: nena.id, saleId: 7, amount: 150);
    expect(await customers.getBalance(nena.id), closeTo(150, 0.0001));
    expect(await customers.getTotalOutstanding(), closeTo(150, 0.0001));

    // A charge never touches the cash or GCash balance.
    expect(await capital.getStoreCash(), 0);
    expect(await capital.getGcashBalance(), 0);

    // Payments must be positive and cannot exceed the outstanding balance.
    expect(
      await customers.recordPayment(
        customerId: nena.id,
        amount: 0,
        account: 'CASH',
      ),
      isFalse,
    );
    expect(
      await customers.recordPayment(
        customerId: nena.id,
        amount: 200,
        account: 'CASH',
      ),
      isFalse,
    );
    expect(await capital.getStoreCash(), 0);

    expect(
      await customers.recordPayment(
        customerId: nena.id,
        amount: 50,
        account: 'CASH',
        note: ' partial ',
      ),
      isTrue,
    );
    expect(await customers.getBalance(nena.id), closeTo(100, 0.0001));
    expect(await capital.getStoreCash(), closeTo(50, 0.0001));
    expect(await capital.getGcashBalance(), 0);

    expect(
      await customers.recordPayment(
        customerId: nena.id,
        amount: 100,
        account: 'GCASH',
      ),
      isTrue,
    );
    expect(await customers.getBalance(nena.id), closeTo(0, 0.0001));
    expect(await capital.getStoreCash(), closeTo(50, 0.0001));
    expect(await capital.getGcashBalance(), closeTo(100, 0.0001));
    expect(await customers.getTotalOutstanding(), 0);

    final entries = await customers.getEntries(nena.id);
    expect(entries.length, 3);
    expect(entries.first.isPayment, isTrue);
    expect(entries.first.account, 'GCASH');
    expect(entries.first.note, isEmpty);
    expect(entries[1].account, 'CASH');
    expect(entries[1].note, 'partial');
    final charge = entries.last;
    expect(charge.isCharge, isTrue);
    expect(charge.saleId, 7);
    expect(charge.amount, closeTo(150, 0.0001));

    final bySale = await customers.getChargeForSale(7);
    expect(bySale?.customerId, nena.id);
    expect(
      await customers.getBalanceAsOfEntry(nena.id, charge.id),
      closeTo(150, 0.0001),
    );
    expect(await customers.getChargeForSale(999), isNull);

    // The accounts list puts customers who still owe money first.
    final ben = await customers.addCustomer('Ben', '');
    await customers.recordCharge(customerId: ben!.id, saleId: 8, amount: 40);
    final accounts = await customers.getAccounts();
    expect(accounts.first.customer.name, 'Ben');
    expect(accounts.first.balance, closeTo(40, 0.0001));
    expect(accounts.last.customer.name, 'Aling Nena');
    expect(accounts.last.hasBalance, isFalse);

    // Customers with ledger history cannot be deleted; empty ones can.
    expect(await customers.deleteCustomer(ben.id), isFalse);
    final temp = await customers.addCustomer('Temp', '');
    expect(await customers.deleteCustomer(temp!.id), isTrue);
    expect(await customers.getCustomerById(temp.id), isNull);

    // Editing a customer trims and persists the values.
    nena.name = '  Aling Nena Dela Cruz ';
    nena.phone = ' 0918 ';
    expect(await customers.updateCustomer(nena), isTrue);
    final reloaded = await customers.getCustomerById(nena.id);
    expect(reloaded!.name, 'Aling Nena Dela Cruz');
    expect(reloaded.phone, '0918');
  });

  test(
    'databases from schema version 26 gain the utang tables on upgrade',
    () async {
      ffi.sqfliteFfiInit();
      sqf.databaseFactory = ffi.databaseFactoryFfi;
      final dir = Directory.systemTemp.createTempSync('rouzsean_pos_upgrade_');
      final path = p.join(dir.path, 'POS.db');
      try {
        // Simulate an existing POS.db written by the previous app version.
        final old = await sqf.openDatabase(
          path,
          options: sqf.OpenDatabaseOptions(
            version: 26,
            onCreate: (db, version) async {
              await db.execute(
                'CREATE TABLE capital (key TEXT PRIMARY KEY, value DOUBLE DEFAULT 0.0);',
              );
            },
          ),
        );
        await old.close();

        final upgraded = await SqliteDatabase.open(path);
        final rows = await upgraded.select(
          "SELECT name FROM sqlite_master WHERE type = 'table' "
          "AND name IN ('customer', 'customer_ledger') ORDER BY name",
        );
        expect(rows.map((r) => r['name']).toList(), [
          'customer',
          'customer_ledger',
        ]);
        await upgraded.execute(
          "INSERT INTO customer (name, phone, created_at) VALUES ('Nena', '', '2026-01-01 08:00:00')",
        );
        final customers = await upgraded.select('SELECT * FROM customer');
        expect(customers.single['name'], 'Nena');
        await upgraded.close();
      } finally {
        try {
          dir.deleteSync(recursive: true);
        } catch (_) {}
      }
    },
  );
}
