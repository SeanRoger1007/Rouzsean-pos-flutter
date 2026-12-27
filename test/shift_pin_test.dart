import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/core/formatters.dart';
import 'package:rouzsean_pos/data/database_contents.dart';
import 'package:rouzsean_pos/data/sqlite_database.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/finance/finance_controller.dart';
import 'package:rouzsean_pos/domain/inventory/product.dart';
import 'package:rouzsean_pos/domain/loading/loading_controller.dart';
import 'package:rouzsean_pos/domain/sale/register.dart';
import 'package:rouzsean_pos/domain/sale/sale.dart';
import 'package:rouzsean_pos/domain/sale/sale_return_controller.dart';
import 'package:rouzsean_pos/domain/security/pin_controller.dart';
import 'package:rouzsean_pos/domain/shift/shift_controller.dart';
import 'package:rouzsean_pos/domain/shift/shift_models.dart';
import 'package:rouzsean_pos/domain/staff/staff_controller.dart';
import 'package:rouzsean_pos/domain/staff/staff_models.dart';
import 'package:rouzsean_pos/domain/utang/customer_controller.dart';
import 'package:rouzsean_pos/services/reading_pdf.dart';
import 'package:rouzsean_pos/services/receipt_pdf.dart';
import 'package:sqflite/sqflite.dart' as sqf;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' as ffi;

import 'helpers/test_env.dart';

bool _isPdf(List<int> bytes) =>
    bytes.length > 5 &&
    bytes[0] == 0x25 &&
    bytes[1] == 0x50 &&
    bytes[2] == 0x44 &&
    bytes[3] == 0x46;

void main() {
  group('shifts and readings', () {
    late TestEnv env;

    setUp(() async {
      env = await TestEnv.create();
    });

    tearDown(() async {
      await env.dispose();
    });

    /// Same money movement as the checkout page for one completed sale.
    Future<Sale> makeSale(
      Product product,
      double qty, {
      required String method,
      required double paid,
      int customerId = -1,
    }) async {
      final register = Register.instance;
      final sale = await register.initiateSale(
        DateTimeStrategy.getCurrentTime(),
      );
      await register.addItem(product, qty);
      sale.paymentMethod = method;
      sale.sellerName = 'Owner';
      sale.paidTotal = paid;
      final saleId = sale.id;
      await register.endSale(DateTimeStrategy.getCurrentTime());
      final capital = CapitalController.instance;
      if (method == 'CASH') {
        await capital.setStoreCash(await capital.getStoreCash() + paid);
      } else if (method == 'GCASH') {
        await capital.setGcashBalance(await capital.getGcashBalance() + paid);
      } else if (method == 'UTANG') {
        await CustomerController.instance.recordCharge(
          customerId: customerId,
          saleId: saleId,
          amount: paid,
        );
      }
      return sale;
    }

    test('opening a shift records the float and register balances, and only one shift can be open', () async {
      final capital = CapitalController.instance;
      await capital.setStoreCash(500);
      await capital.setGcashBalance(250);
      final controller = ShiftController.instance;

      expect(await controller.getOpenShift(), isNull);
      final shift = await controller.openShift(
        openedBy: '  Ana  ',
        openingCash: 500,
      );
      expect(shift, isNotNull);
      expect(shift!.isOpen, isTrue);
      expect(shift.openedBy, 'Ana');
      expect(shift.openingCash, 500);
      expect(shift.registerAtOpen, 500);
      expect(shift.gcashAtOpen, 250);

      final open = await controller.getOpenShift();
      expect(open, isNotNull);
      expect(open!.id, shift.id);
      expect(
        await controller.openShift(openedBy: 'Ben', openingCash: 10),
        isNull,
      );
      expect(
        () => controller.openShift(openedBy: 'Ben', openingCash: -1),
        throwsArgumentError,
      );
      expect(await controller.getClosedShifts(), isEmpty);
    });

    test('X-reading totals sales by method, refunds, collections, loading, expenses and expected cash', () async {
      final capital = CapitalController.instance;
      await capital.setStoreCash(1000);
      await capital.setGcashBalance(500);
      final coke = await env.addProduct('Coke', price: 20, stock: 50, cost: 15);
      final sprite = await env.addProduct(
        'Sprite',
        price: 15,
        stock: 50,
        cost: 10,
      );
      final royal = await env.addProduct(
        'Royal',
        price: 25,
        stock: 50,
        cost: 20,
      );
      final nena = await CustomerController.instance.addCustomer('Nena', '');

      final controller = ShiftController.instance;
      final shift = (await controller.openShift(
        openedBy: 'Ana',
        openingCash: 1000,
      ))!;

      // Three sales: CASH 40, GCASH 15, UTANG 25.
      await makeSale(coke, 2, method: 'CASH', paid: 40);
      final gcashSale = await makeSale(sprite, 1, method: 'GCASH', paid: 15);
      await makeSale(royal, 1, method: 'UTANG', paid: 25, customerId: nena!.id);

      // Utang payment into the cash register.
      expect(
        await CustomerController.instance.recordPayment(
          customerId: nena.id,
          amount: 10,
          account: 'CASH',
        ),
        isTrue,
      );

      // A cash expense and a GCash withdrawal.
      final finance = FinanceController.instance;
      final today = DateTimeStrategy.getSQLDateFormat(DateTimeStrategy.now());
      final bill = await finance.findOrCreateCategory('Batelec', 'EXPENSE');
      await finance.addTransaction(
        bill,
        30,
        today,
        'CASH',
        'Electric bill',
        'EXPENSE',
      );
      final ownerUse = await finance.findOrCreateCategory(
        'OWNER_USE',
        'EXPENSE',
      );
      await finance.addTransaction(
        ownerUse,
        20,
        today,
        'GCASH',
        'Withdrawal',
        'EXPENSE',
      );

      // E-loading sold for cash (the loading page adds the price to the cash
      // register the same way).
      final loading = LoadingController.instance;
      final globe = (await loading.getAllCategories()).firstWhere(
        (c) => c.name == 'Globe',
      );
      await loading.restock(globe, 100, 100);
      expect(await loading.sell(globe, null, 50, 55, 'CASH'), isTrue);
      await capital.setStoreCash(await capital.getStoreCash() + 55);

      // Someone edited the Cash Register by hand (+5) during the shift.
      await capital.setStoreCash(await capital.getStoreCash() + 5);

      // The GCash sale is then voided during the same shift.
      expect(
        await SaleReturnController.instance.voidSale(saleId: gcashSale.id),
        isNull,
      );

      // Register: 1000 + 40 + 10 - 30 + 55 + 5 = 1080.
      // GCash: 500 + 15 - 20 - 15 = 480.
      final reading = await controller.readingFor(shift);
      expect(reading.isFinal, isFalse);
      expect(reading.cashier, 'Ana');
      expect(reading.totals.salesCount, 3);
      expect(reading.totals.grossSales, 80);
      expect(reading.totals.discounts, 0);
      expect(reading.totals.cashSales, 40);
      expect(reading.totals.gcashSales, 15);
      expect(reading.totals.utangSales, 25);

      expect(reading.totals.returnCount, 1);
      expect(reading.totals.voidCount, 1);
      expect(reading.totals.cashRefunds, 0);
      expect(reading.totals.gcashRefunds, 15);
      expect(reading.totals.utangRefunds, 0);
      expect(reading.totalRefunds, 15);
      expect(reading.netSales, 65);
      expect(reading.netCashSales, 40);
      expect(reading.netGcashSales, 0);
      expect(reading.netUtangSales, 25);

      expect(reading.totals.cashCollections, 10);
      expect(reading.totals.gcashCollections, 0);
      expect(reading.totals.cashLoadingSales, 55);
      expect(reading.totals.gcashLoadingSales, 0);
      expect(reading.totals.cashExpenses, 30);
      expect(reading.totals.gcashExpenses, 20);
      expect(reading.totals.cashIncome, 0);
      expect(reading.totals.gcashIncome, 0);
      expect(reading.totals.expenseCount, 2);

      expect(reading.registerNow, 1080);
      expect(reading.gcashNow, 480);
      expect(reading.cashRegisterDelta, 80);
      expect(reading.cashItemized, 75);
      expect(reading.cashOther, 5);
      expect(reading.expectedCash, 1080);
      expect(reading.gcashNetChange, -20);
      expect(reading.gcashItemized, -20);
      expect(reading.gcashOther, 0);
      expect(reading.countedCash, isNull);
      expect(reading.variance, isNull);

      // The report blocks carry the same numbers for the screen and the PDF.
      final cashBlock = buildReadingBlocks(reading)
          .firstWhere((b) => b.title == 'CASH DRAWER');
      ReadingLine line(String label) =>
          cashBlock.lines.firstWhere((l) => l.label == label);
      expect(line('Opening float').amount, 1000);
      expect(line('Cash sales').amount, 40);
      expect(line('Utang payments (cash)').amount, 10);
      expect(line('Loading sales (cash)').amount, 55);
      expect(line('Cash expenses').amount, -30);
      expect(line('Other adjustments').amount, 5);
      expect(line('Expected cash').amount, 1080);
      expect(line('Expected cash').strong, isTrue);
    });

    test('closing a shift freezes the Z-reading, records the variance and updates the register', () async {
      final capital = CapitalController.instance;
      await capital.setStoreCash(1000);
      await capital.setGcashBalance(200);
      final coke = await env.addProduct('Coke', price: 20, stock: 50, cost: 15);
      final controller = ShiftController.instance;
      final shift = (await controller.openShift(
        openedBy: 'Ana',
        openingCash: 1000,
      ))!;

      await makeSale(coke, 1, method: 'CASH', paid: 20); // register 1020
      await makeSale(coke, 1, method: 'GCASH', paid: 20); // gcash 220

      // Close with 10 short of the expected 1020.
      final result = await controller.closeShift(
        shift: shift,
        closedBy: 'Owner',
        countedCash: 1010,
        notes: '  short for change  ',
      );
      expect(result.error, isNull);
      final z = result.reading!;
      expect(z.isFinal, isTrue);
      expect(z.expectedCash, 1020);
      expect(z.countedCash, 1010);
      expect(z.variance, -10);
      expect(z.hasVariance, isTrue);
      expect(z.closedBy, 'Owner');
      expect(z.notes, 'short for change');
      expect(z.netSales, 40);
      expect(z.gcashNow, 220);
      expect(await capital.getStoreCash(), 1010);

      // The shift is closed and stored with its snapshot.
      expect(await controller.getOpenShift(), isNull);
      final closed = await controller.getClosedShifts();
      expect(closed.length, 1);
      expect(closed.single.id, shift.id);
      expect(closed.single.countedCash, 1010);
      expect(closed.single.expectedCash, 1020);
      expect(closed.single.variance, -10);
      expect(closed.single.totalSales, 40);
      expect(closed.single.closedBy, 'Owner');
      expect(closed.single.reportJson, isNotEmpty);

      // Later sales and balance changes do not alter the frozen Z-reading.
      await makeSale(coke, 1, method: 'CASH', paid: 20);
      final again = await controller.readingFor(closed.single);
      expect(again.isFinal, isTrue);
      expect(again.expectedCash, 1020);
      expect(again.countedCash, 1010);
      expect(again.variance, -10);
      expect(again.registerNow, 1020);
      expect(again.totals.salesCount, 2);

      // Closing twice is rejected; bad counted amounts are rejected too.
      final second = await controller.closeShift(
        shift: closed.single,
        closedBy: 'Owner',
        countedCash: 1000,
      );
      expect(second.reading, isNull);
      expect(second.error, 'This shift is already closed.');

      // A new shift starts from the updated register (1010 + 20 = 1030).
      final next = (await controller.openShift(
        openedBy: 'Ben',
        openingCash: 1030,
      ))!;
      expect(next.registerAtOpen, 1030);
      expect(next.gcashAtOpen, 220);
      expect(
        (await controller.closeShift(
          shift: next,
          closedBy: 'Ben',
          countedCash: -1,
        )).error,
        'Enter a valid counted cash amount.',
      );

      // Over by 15 with the register update turned off keeps the register.
      await capital.setStoreCash(1040); // +10 over the 1030 opening float
      final over = await controller.closeShift(
        shift: next,
        closedBy: 'Ben',
        countedCash: 1055,
        updateRegister: false,
      );
      expect(over.reading!.variance, 15);
      expect(over.reading!.hasVariance, isTrue);
      expect(await capital.getStoreCash(), 1040);
      expect((await controller.getClosedShifts()).length, 2);
    });

    test('reading JSON round-trips and the reading PDF is generated for 58 mm and 80 mm paper', () async {
      final reading = ShiftReading(
        shiftId: 4,
        isFinal: true,
        openedAt: '2026-12-27 08:00:00',
        asOf: '2026-12-27 17:30:00',
        cashier: 'Ana',
        closedBy: 'Owner',
        openingCash: 1000,
        registerAtOpen: 1500,
        registerNow: 1080,
        gcashAtOpen: 500,
        gcashNow: 480,
        countedCash: 1060,
        notes: 'Short for change',
        totals: ShiftTotals(
          salesCount: 3,
          grossSales: 80,
          discounts: 4,
          cashSales: 40,
          gcashSales: 15,
          utangSales: 25,
          returnCount: 1,
          voidCount: 1,
          gcashRefunds: 15,
          cashCollections: 10,
          cashLoadingSales: 55,
          cashExpenses: 30,
          gcashExpenses: 20,
          expenseCount: 2,
        ),
      );
      final decoded = ShiftReading.fromJson(
        (jsonDecode(jsonEncode(reading.toJson())) as Map)
            .cast<String, Object?>(),
      );
      expect(decoded.shiftId, 4);
      expect(decoded.isFinal, isTrue);
      expect(decoded.cashier, 'Ana');
      expect(decoded.closedBy, 'Owner');
      expect(decoded.countedCash, 1060);
      expect(decoded.notes, 'Short for change');
      expect(decoded.expectedCash, reading.expectedCash);
      expect(decoded.variance, reading.variance);
      expect(decoded.totals.gcashRefunds, 15);

      final pdf58 = await buildReadingPdf(
        reading,
        format: receiptPaperFormat('58'),
      );
      final pdf80 = await buildReadingPdf(
        reading,
        format: receiptPaperFormat('80'),
      );
      expect(_isPdf(pdf58), isTrue);
      expect(_isPdf(pdf80), isTrue);
      expect(pdf58.length, greaterThan(500));
      expect(pdf80.length, greaterThan(500));
    });

    test('zero refund lines print as ₱0.00, never ₱-0.00', () {
      final reading = ShiftReading(
        shiftId: 1,
        isFinal: false,
        openedAt: '2026-12-27 08:00:00',
        asOf: '2026-12-27 08:05:00',
        cashier: 'Owner',
        openingCash: 0,
        registerAtOpen: 0,
        registerNow: 0,
        gcashAtOpen: 0,
        gcashNow: 0,
        totals: ShiftTotals(),
      );
      final lines = [
        for (final block in buildReadingBlocks(reading)) ...block.lines,
      ];
      final refunds = lines.where(
        (l) => l.label.contains('refunds') || l.label.contains('reversals'),
      );
      expect(refunds.length, 5);
      for (final line in refunds) {
        expect(peso(line.amount!), '₱0.00');
      }
      expect(peso(-0.0), '₱0.00');
    });
  });

  group('PIN roles', () {
    late TestEnv env;

    setUp(() async {
      env = await TestEnv.create();
    });

    tearDown(() async {
      await env.dispose();
    });

    test('PINs are validated, hashed and never stored in plain text', () async {
      expect(PinController.isValidPin('1234'), isTrue);
      expect(PinController.isValidPin('0000'), isTrue);
      expect(PinController.isValidPin('123'), isFalse);
      expect(PinController.isValidPin('12345'), isFalse);
      expect(PinController.isValidPin('12a4'), isFalse);
      expect(PinController.isValidPin(' 1234'), isFalse);

      final hash = PinController.hashPin('1234');
      expect(hash, isNot('1234'));
      expect(hash.length, 64);
      expect(PinController.hashPin('1234'), hash);
      expect(PinController.hashPin('4321'), isNot(hash));

      final pin = PinController.instance;
      await pin.setOwnerPin('4321');
      expect(pin.hasOwnerPin, isTrue);
      expect(PinController.hashPin('4321'), isNot('4321'));
      expect(() => pin.setOwnerPin('12'), throwsArgumentError);
      await pin.removeOwnerPin();
      expect(pin.hasOwnerPin, isFalse);
    });

    test('staff roles and PIN hashes are saved and read back', () async {
      final staff = StaffController.instance;
      final managerId = await staff.addStaff(
        'Ana',
        500,
        8,
        posRole: Staff.roleManager,
        pinHash: PinController.hashPin('2222'),
      );
      await staff.addStaff('Ben', 300, 12);
      var list = await staff.getAllStaff();
      final ana = list.firstWhere((s) => s.id == managerId);
      expect(ana.isManager, isTrue);
      expect(ana.hasPin, isTrue);
      expect(ana.roleLabel, 'Manager');
      expect(ana.pinHash, isNot('2222'));
      final ben = list.firstWhere((s) => s.name == 'Ben');
      expect(ben.posRole, Staff.roleCashier);
      expect(ben.hasPin, isFalse);
      expect(ben.roleLabel, 'Cashier');

      ben.posRole = Staff.roleManager;
      ben.pinHash = PinController.hashPin('1111');
      expect(await staff.updateStaff(ben), isTrue);
      list = await staff.getAllStaff();
      final updated = list.firstWhere((s) => s.id == ben.id);
      expect(updated.isManager, isTrue);
      expect(updated.pinHash, PinController.hashPin('1111'));

      // Clearing the PIN turns it back into a plain count.
      updated.posRole = Staff.roleCashier;
      updated.pinHash = '';
      await staff.updateStaff(updated);
      final cleared = (await staff.getAllStaff()).firstWhere(
        (s) => s.id == ben.id,
      );
      expect(cleared.hasPin, isFalse);
      expect(cleared.isManager, isFalse);
    });

    test('roles decide which PIN unlocks each protected action', () async {
      final staff = StaffController.instance;
      final pin = PinController.instance;
      await staff.addStaff(
        'Ana',
        500,
        8,
        posRole: Staff.roleManager,
        pinHash: PinController.hashPin('2222'),
      );
      await staff.addStaff(
        'Ben',
        300,
        12,
        posRole: Staff.roleCashier,
        pinHash: PinController.hashPin('1111'),
      );
      await pin.setOwnerPin('9999');

      expect(await pin.hasAnyPin, isTrue);
      for (final action in PinAction.values) {
        expect(await pin.canSatisfy(action), isTrue, reason: action.name);
      }

      // Manager PIN: void / refund, stock adjustment, close shift.
      expect(
        (await pin.verify('2222', PinAction.voidRefund))!.role,
        PinRole.manager,
      );
      expect((await pin.verify('2222', PinAction.voidRefund))!.name, 'Ana');
      expect(await pin.verify('2222', PinAction.stockAdjust), isNotNull);
      expect(await pin.verify('2222', PinAction.closeShift), isNotNull);
      expect(await pin.verify('2222', PinAction.restoreBackup), isNull);
      expect(await pin.verify('2222', PinAction.manageStaff), isNull);
      expect(await pin.verify('2222', PinAction.ownerSettings), isNull);

      // Cashier PIN: only closing a shift.
      expect(
        (await pin.verify('1111', PinAction.closeShift))!.role,
        PinRole.cashier,
      );
      expect(await pin.verify('1111', PinAction.voidRefund), isNull);
      expect(await pin.verify('1111', PinAction.stockAdjust), isNull);
      expect(await pin.verify('1111', PinAction.restoreBackup), isNull);

      // Owner PIN: everything.
      expect(
        (await pin.verify('9999', PinAction.restoreBackup))!.role,
        PinRole.owner,
      );
      expect((await pin.verify('9999', PinAction.manageStaff))!.name, 'Owner');
      expect(await pin.verify('9999', PinAction.ownerSettings), isNotNull);
      expect(await pin.verify('9999', PinAction.voidRefund), isNotNull);
      expect(await pin.verify('9999', PinAction.closeShift), isNotNull);

      // Wrong or malformed PINs never pass.
      expect(await pin.verify('0000', PinAction.closeShift), isNull);
      expect(await pin.verify('222', PinAction.voidRefund), isNull);
      expect(await pin.verify('2222x', PinAction.voidRefund), isNull);

      // Without an owner PIN nothing owner-only can be unlocked.
      await pin.removeOwnerPin();
      expect(await pin.canSatisfy(PinAction.restoreBackup), isFalse);
      expect(await pin.canSatisfy(PinAction.manageStaff), isFalse);
      expect(await pin.canSatisfy(PinAction.ownerSettings), isFalse);
      expect(await pin.canSatisfy(PinAction.voidRefund), isTrue);
      expect(await pin.canSatisfy(PinAction.closeShift), isTrue);
      expect(await pin.verify('9999', PinAction.restoreBackup), isNull);
    });

    test('with no PINs configured nothing is locked; a cashier-only PIN protects only shift closing', () async {
      final pin = PinController.instance;
      expect(await pin.hasAnyPin, isFalse);
      for (final action in PinAction.values) {
        expect(await pin.canSatisfy(action), isFalse, reason: action.name);
      }

      await StaffController.instance.addStaff(
        'Ben',
        300,
        12,
        pinHash: PinController.hashPin('1111'),
      );
      expect(await pin.hasAnyPin, isTrue);
      expect(await pin.canSatisfy(PinAction.closeShift), isTrue);
      expect(await pin.canSatisfy(PinAction.voidRefund), isFalse);
      expect(await pin.canSatisfy(PinAction.stockAdjust), isFalse);
      expect(await pin.canSatisfy(PinAction.restoreBackup), isFalse);
      expect(await pin.canSatisfy(PinAction.manageStaff), isFalse);
    });
  });

  test('databases from schema version 29 gain the shift table and staff PIN columns on upgrade', () async {
    ffi.sqfliteFfiInit();
    sqf.databaseFactory = ffi.databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('rouzsean_pos_upgrade30_');
    final path = p.join(dir.path, 'POS.db');
    try {
      // Simulate a POS.db written by the previous version (schema 29).
      final old = await sqf.openDatabase(
        path,
        options: sqf.OpenDatabaseOptions(
          version: 29,
          onCreate: (db, version) async {
            await db.execute(
              'CREATE TABLE staff (_id INTEGER PRIMARY KEY, name TEXT, role TEXT, daily_salary DOUBLE, default_hours DOUBLE DEFAULT 12.0);',
            );
            await db.execute(
              "INSERT INTO staff (name, role, daily_salary, default_hours) VALUES ('Ana', '', 400.0, 8.0);",
            );
          },
        ),
      );
      await old.close();

      expect(DatabaseContents.databaseVersion, 30);
      final upgraded = await SqliteDatabase.open(path);
      final tables = await upgraded.select(
        "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'shift'",
      );
      expect(tables.length, 1);

      // Existing staff keep their data and get the default role / empty PIN.
      final staffRows = await upgraded.select('SELECT * FROM staff');
      expect(staffRows.single['name'], 'Ana');
      expect(staffRows.single['daily_salary'], 400.0);
      expect(staffRows.single['pos_role'], 'CASHIER');
      expect(staffRows.single['pin_hash'], '');

      await upgraded.execute(
        "INSERT INTO shift (status, opened_at, opened_by, opening_cash, register_at_open, gcash_at_open) VALUES ('OPEN', '2026-12-27 08:00:00', 'Ana', 500.0, 500.0, 100.0)",
      );
      final shifts = await upgraded.select('SELECT * FROM shift');
      expect(shifts.single['opened_by'], 'Ana');
      expect(shifts.single['status'], 'OPEN');
      await upgraded.close();
    } finally {
      try {
        dir.deleteSync(recursive: true);
      } catch (_) {}
    }
  });
}
