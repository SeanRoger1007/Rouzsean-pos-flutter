import 'package:flutter_test/flutter_test.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/finance/finance_controller.dart';
import 'package:rouzsean_pos/domain/staff/staff_controller.dart';

import 'helpers/test_env.dart';

void main() {
  late TestEnv env;

  setUp(() async {
    env = await TestEnv.create();
  });

  tearDown(() async {
    await env.dispose();
  });

  test(
    'finance transactions move cash and GCash balances and roll up totals',
    () async {
      final capital = CapitalController.instance;
      await capital.setStoreCash(1000);
      await capital.setGcashBalance(500);
      final finance = FinanceController.instance;

      final inventoryCat = await finance.findOrCreateCategory(
        'Inventory',
        'EXPENSE',
      );
      expect(
        inventoryCat,
        greaterThan(0),
        reason: 'seeded default category is reused',
      );
      expect(
        await finance.findOrCreateCategory('inventory', 'EXPENSE'),
        inventoryCat,
        reason: 'lookup is case-insensitive',
      );

      await finance.addTransaction(
        inventoryCat,
        200,
        '2026-01-05 10:00:00',
        'CASH',
        'Restock',
        'EXPENSE',
      );
      expect(await capital.getStoreCash(), closeTo(800, 0.0001));

      await finance.addTransaction(
        inventoryCat,
        100,
        '2026-01-05 11:00:00',
        'GCASH',
        'Restock g',
        'EXPENSE',
      );
      expect(await capital.getGcashBalance(), closeTo(400, 0.0001));

      final incomeCat = await finance.findOrCreateCategory(
        'Other Income',
        'INCOME',
      );
      await finance.addTransaction(
        incomeCat,
        300,
        '2026-01-05 12:00:00',
        'CASH',
        'Misc',
        'INCOME',
      );
      expect(await capital.getStoreCash(), closeTo(1100, 0.0001));

      // Expenses typed in mixed case are stored per type.
      final customId = await finance.findOrCreateCategory(
        'Custom Expense',
        'EXPENSE',
      );
      expect(
        await finance.findOrCreateCategory('Custom Expense', 'EXPENSE'),
        customId,
      );
      expect(
        await finance.findOrCreateCategory('Custom Expense', 'EXPENSE'),
        isNot(inventoryCat),
      );

      expect(
        await finance.getTotalAmountBetween(
          'EXPENSE',
          'CASH',
          '2026-01-05',
          '2026-01-05',
        ),
        closeTo(200, 0.0001),
      );
      expect(
        await finance.getTotalAmountBetween(
          'EXPENSE',
          null,
          '2026-01-01',
          '2026-01-31',
        ),
        closeTo(300, 0.0001),
      );
      expect(
        await finance.getTotalAmountBetween(
          'EXPENSE',
          null,
          '2026-02-01',
          '2026-02-28',
        ),
        closeTo(0, 0.0001),
      );

      final txs = await finance.getTransactionsBetween(
        'EXPENSE',
        '2026-01-01',
        '2026-01-31',
      );
      expect(txs.length, 2);
      expect(txs.map((t) => t.categoryName).toSet(), {'Inventory'});
      expect(txs.map((t) => t.account).toSet(), {'CASH', 'GCASH'});
      expect(txs.map((t) => t.notes).toSet(), {'Restock', 'Restock g'});

      // Deleting a category keeps history with the 'Deleted Category' fallback.
      await finance.deleteCategory(inventoryCat);
      final after = await finance.getTransactionsBetween(
        'EXPENSE',
        '2026-01-01',
        '2026-01-31',
      );
      expect(after.every((t) => t.categoryName == 'Deleted Category'), isTrue);
      expect(
        (await finance.getCategories('EXPENSE'))
            .any((c) => c.id == inventoryCat),
        isFalse,
      );
    },
  );

  test('staff attendance, hour overrides and prorated salary', () async {
    final staff = StaffController.instance;
    final anaId = await staff.addStaff('Ana', 300, 12);
    final benId = await staff.addStaff('Ben', 240, 8);

    expect(await staff.getStaffNamesWorkedOn('2026-01-05'), 'None');
    expect(await staff.getTotalSalaryForDate('2026-01-05'), 0);

    await staff.toggleWork(anaId, '2026-01-05', true);
    expect(await staff.hasWorkedToday(anaId, '2026-01-05'), isTrue);
    expect(
      await staff.getTotalSalaryForDate('2026-01-05'),
      closeTo(300, 0.0001),
    );
    expect(await staff.getStaffNamesWorkedOn('2026-01-05'), 'Ana');

    // Re-toggling on does not add a duplicate log.
    await staff.toggleWork(anaId, '2026-01-05', true);
    expect((await staff.getWorkLogsForDate('2026-01-05')).length, 1);

    // Overriding hours replaces the log instead of adding a second one.
    await staff.setWorkHours(anaId, '2026-01-05', 6);
    final logs = await staff.getWorkLogsForDate('2026-01-05');
    expect(logs.length, 1);
    expect(logs.single.hoursWorked, 6);
    expect(
      await staff.getTotalSalaryForDate('2026-01-05'),
      closeTo(150, 0.0001),
    );

    await staff.toggleWork(benId, '2026-01-05', true);
    expect(await staff.getStaffNamesWorkedOn('2026-01-05'), 'Ana, Ben');
    expect(
      await staff.getTotalSalaryForDate('2026-01-05'),
      closeTo(390, 0.0001),
    );
    expect(
      await staff.getTotalSalaryBetween('2026-01-01', '2026-01-31'),
      closeTo(390, 0.0001),
    );
    expect(await staff.getStaffWorkedCount('2026-01-05'), 2);

    await staff.toggleWork(anaId, '2026-01-05', false);
    expect(await staff.hasWorkedToday(anaId, '2026-01-05'), isFalse);
    expect(
      await staff.getTotalSalaryForDate('2026-01-05'),
      closeTo(240, 0.0001),
    );

    // Updating a staff member changes future salary computations.
    final all = await staff.getAllStaff();
    final ben = all.firstWhere((s) => s.id == benId);
    ben.dailySalary = 320;
    await staff.updateStaff(ben);
    await staff.toggleWork(anaId, '2026-01-06', true);
    expect(
      await staff.getTotalSalaryForDate('2026-01-06'),
      closeTo(300, 0.0001),
    );

    // Deleting a staff member removes their logs too.
    await staff.deleteStaff(benId);
    expect((await staff.getAllStaff()).length, 1);
    expect(await staff.hasWorkedToday(benId, '2026-01-05'), isFalse);
  });

  test('capital writes upsert so missing keys are recreated', () async {
    final capital = CapitalController.instance;
    await capital.setStoreCash(100);
    await capital.setGcashBalance(50);
    expect(await capital.getStoreCash(), closeTo(100, 0.0001));
    expect(await capital.getGcashBalance(), closeTo(50, 0.0001));

    // Simulate a restored / legacy database that lacks the capital rows.
    await env.db.execute('DELETE FROM capital');
    expect(await capital.getStoreCash(), 0);
    expect(await capital.getGcashBalance(), 0);

    await capital.setStoreCash(275.5);
    await capital.setGcashBalance(42);
    expect(await capital.getStoreCash(), closeTo(275.5, 0.0001));
    expect(await capital.getGcashBalance(), closeTo(42, 0.0001));
  });
}
