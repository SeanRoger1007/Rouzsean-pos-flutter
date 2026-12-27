import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rouzsean_pos/core/app_state.dart';
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/core/prefs.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/inventory/product.dart';
import 'package:rouzsean_pos/domain/sale/register.dart';
import 'package:rouzsean_pos/domain/sale/sale_return_controller.dart';
import 'package:rouzsean_pos/domain/security/pin_controller.dart';
import 'package:rouzsean_pos/domain/shift/shift_controller.dart';
import 'package:rouzsean_pos/domain/staff/staff_controller.dart';
import 'package:rouzsean_pos/domain/staff/staff_models.dart';
import 'package:rouzsean_pos/domain/theme_controller.dart';
import 'package:rouzsean_pos/ui/inventory/inventory_page.dart';
import 'package:rouzsean_pos/ui/sale/receipt_preview_page.dart';
import 'package:rouzsean_pos/ui/sale/sale_return_page.dart';
import 'package:rouzsean_pos/ui/settings/settings_page.dart';
import 'package:rouzsean_pos/ui/shift/shift_page.dart';
import 'package:rouzsean_pos/ui/staff/staff_page.dart';

import 'helpers/test_env.dart';

void useTallPhoneSurface(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Widget wrapWithProviders(Widget child, AppState appState) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider<AppState>.value(value: appState),
      ChangeNotifierProvider<ThemeController>(create: (_) => ThemeController()),
    ],
    child: MaterialApp(home: child),
  );
}

Future<void> pumpFrames(
  WidgetTester tester, {
  int frames = 8,
  Duration step = const Duration(milliseconds: 60),
}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(step);
  }
}

/// Completes one sale exactly like the checkout page does.
Future<int> makeSale(
  TestEnv env,
  String productName,
  double paid, {
  String method = 'CASH',
}) async {
  final register = Register.instance;
  final products = await env.inventory.productCatalog.getAllProduct();
  final product = products.firstWhere((Product p) => p.name == productName);
  final sale = await register.initiateSale(DateTimeStrategy.getCurrentTime());
  await register.addItem(product, 1);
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
  }
  return saleId;
}

void main() {
  testWidgets(
    'shift page opens a shift, shows an X-reading and closes with a Z-reading',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        await env.addProduct('Coke', price: 20, stock: 10);
        await CapitalController.instance.setStoreCash(500);
        await CapitalController.instance.setGcashBalance(100);
      });

      await tester.pumpWidget(
        wrapWithProviders(const Scaffold(body: ShiftPage()), env.appState),
      );
      await pumpFrames(tester, frames: 12);

      expect(find.text('No shift open'), findsOneWidget);
      expect(find.text('Z-READING HISTORY'), findsOneWidget);
      expect(find.textContaining('No closed shifts yet'), findsOneWidget);

      // Open shift: the float is prefilled with the cash register balance.
      await tester.tap(find.byKey(const Key('shift-open-button')));
      await pumpFrames(tester, frames: 14);
      expect(find.text('Open Shift'), findsOneWidget);
      final floatField = tester.widget<TextField>(
        find.byKey(const Key('shift-float-field')),
      );
      expect(floatField.controller!.text, '500.00');
      expect(find.textContaining('Cash Register now: ₱500.00'), findsOneWidget);

      await tester.tap(find.byKey(const Key('shift-open-confirm')));
      await pumpFrames(tester, frames: 16);
      expect(find.text('SHIFT OPEN'), findsOneWidget);
      expect(find.text('Opening float'), findsOneWidget);
      expect(find.byKey(const Key('shift-x-reading')), findsOneWidget);
      expect(find.byKey(const Key('shift-close-button')), findsOneWidget);

      // Ring up a ₱20 cash sale during the shift; the page refreshes.
      await tester.runAsync(() => makeSale(env, 'Coke', 20));
      env.appState.refreshAll();
      await pumpFrames(tester, frames: 12);
      // Cash sales and net sales are both ₱20.00; expected cash is ₱520.00.
      expect(find.text('₱20.00'), findsNWidgets(2));
      expect(find.text('₱520.00'), findsOneWidget);

      // X-reading: live totals, the shift stays open.
      await tester.tap(find.byKey(const Key('shift-x-reading')));
      await pumpFrames(tester, frames: 16);
      expect(find.text('X-Reading'), findsOneWidget);
      expect(find.text('X-READING'), findsOneWidget);
      expect(find.text('MID-SHIFT'), findsOneWidget);
      expect(find.text('SALES'), findsOneWidget);
      expect(find.text('CASH DRAWER'), findsOneWidget);
      expect(find.text('GCASH'), findsOneWidget);
      expect(find.text('Expected cash'), findsOneWidget);
      expect(find.text('₱520.00'), findsOneWidget);
      expect(find.text('PRINT READING'), findsOneWidget);
      expect(find.textContaining('X-reading only'), findsOneWidget);
      expect(
        await tester.runAsync(() => ShiftController.instance.getOpenShift()),
        isNotNull,
      );

      await tester.tap(find.byTooltip('Back'));
      await pumpFrames(tester, frames: 14);
      expect(find.text('SHIFT OPEN'), findsOneWidget);

      // Close shift: 510 counted vs 520 expected -> short by 10.
      await tester.tap(find.byKey(const Key('shift-close-button')));
      await pumpFrames(tester, frames: 14);
      expect(find.text('Close Shift (Z-Reading)'), findsOneWidget);
      // The label and amount appear on the shift card behind and in the dialog.
      expect(find.text('Expected cash in drawer'), findsNWidgets(2));
      expect(find.text('₱520.00'), findsNWidgets(2));
      expect(find.textContaining('Enter the cash you counted'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('shift-counted-field')),
        '510',
      );
      await tester.pump();
      expect(find.text('Short ₱10.00'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('shift-notes-field')),
        'short for change',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('shift-close-confirm')));
      await pumpFrames(tester, frames: 18);

      // Z-reading page with the frozen numbers.
      expect(find.text('Z-Reading'), findsOneWidget);
      expect(find.text('Z-READING'), findsOneWidget);
      expect(find.text('FINAL'), findsOneWidget);
      expect(find.text('Counted cash'), findsOneWidget);
      expect(find.text('Short'), findsOneWidget);
      expect(find.text('₱10.00'), findsOneWidget);
      expect(find.text('NOTES'), findsOneWidget);
      expect(find.text('short for change'), findsOneWidget);
      expect(find.textContaining('This Z-reading is saved'), findsOneWidget);

      final open = await tester.runAsync(
        () => ShiftController.instance.getOpenShift(),
      );
      expect(open, isNull);
      final closed = await tester.runAsync(
        () => ShiftController.instance.getClosedShifts(),
      );
      expect(closed!.length, 1);
      expect(closed.single.variance, -10);
      expect(closed.single.totalSales, 20);
      expect(closed.single.closedBy, 'Owner');
      expect(
        await tester.runAsync(() => CapitalController.instance.getStoreCash()),
        510,
      );

      // Back on the shift page: no open shift, the Z-reading is in history.
      await tester.tap(find.byTooltip('Back'));
      await pumpFrames(tester, frames: 16);
      expect(find.text('No shift open'), findsOneWidget);
      expect(find.text('Shift #1 · Owner'), findsOneWidget);
      expect(find.text('SHORT ₱10.00'), findsOneWidget);
      expect(find.text('1 closed'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets('closing a shift asks for a staff PIN when PINs are in use', (
    tester,
  ) async {
    useTallPhoneSurface(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await TestEnv.create(noIsolate: true);
      await env.addProduct('Coke', price: 20, stock: 10);
      await CapitalController.instance.setStoreCash(100);
      await StaffController.instance.addStaff(
        'Ben',
        300,
        12,
        pinHash: PinController.hashPin('1111'),
      );
      await ShiftController.instance.openShift(
        openedBy: 'Owner',
        openingCash: 100,
      );
    });

    await tester.pumpWidget(
      wrapWithProviders(const Scaffold(body: ShiftPage()), env.appState),
    );
    await pumpFrames(tester, frames: 12);
    expect(find.text('SHIFT OPEN'), findsOneWidget);

    await tester.tap(find.byKey(const Key('shift-close-button')));
    await pumpFrames(tester, frames: 14);
    await tester.enterText(find.byKey(const Key('shift-counted-field')), '100');
    await tester.pump();
    expect(find.text('Balanced'), findsOneWidget);
    await tester.tap(find.byKey(const Key('shift-close-confirm')));
    await pumpFrames(tester, frames: 14);

    // Staff PIN prompt; a wrong PIN is rejected, Ben's PIN closes the shift.
    expect(find.text('Staff PIN Required'), findsOneWidget);
    expect(
      find.text('Enter the staff PIN to continue: Close Shift.'),
      findsOneWidget,
    );
    await tester.enterText(find.byKey(const Key('pin-field')), '0000');
    await tester.tap(find.byKey(const Key('pin-submit')));
    await pumpFrames(tester, frames: 10);
    expect(find.text('Incorrect PIN'), findsOneWidget);
    expect(find.text('Staff PIN Required'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('pin-field')), '1111');
    await tester.tap(find.byKey(const Key('pin-submit')));
    await pumpFrames(tester, frames: 18);
    expect(find.text('Z-Reading'), findsOneWidget);
    expect(find.text('Closed by'), findsOneWidget);
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text('Balanced'), findsOneWidget);
    final closed = await tester.runAsync(
      () => ShiftController.instance.getClosedShifts(),
    );
    expect(closed!.single.closedBy, 'Ben');
    expect(closed.single.variance, 0);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() => env.dispose());
  });

  testWidgets(
    'stock adjustment asks for a Manager or Owner PIN and rejects a cashier PIN',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
        await CapitalController.instance.setStoreCash(100);
        await StaffController.instance.addStaff(
          'Ana',
          500,
          8,
          posRole: Staff.roleManager,
          pinHash: PinController.hashPin('2222'),
        );
        await StaffController.instance.addStaff(
          'Ben',
          300,
          12,
          pinHash: PinController.hashPin('1111'),
        );
      });

      await tester.pumpWidget(
        wrapWithProviders(const Scaffold(body: InventoryPage()), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      await tester.tap(find.text('Coke'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stock Adjustment'));
      await pumpFrames(tester, frames: 14);

      expect(find.text('Manager PIN Required'), findsOneWidget);
      expect(
        find.text(
          'Enter the Manager or Owner PIN to continue: Stock Adjustment.',
        ),
        findsOneWidget,
      );
      expect(find.text('ON HAND'), findsNothing);

      // Cashier PIN is not allowed for stock adjustments.
      await tester.enterText(find.byKey(const Key('pin-field')), '1111');
      await tester.tap(find.byKey(const Key('pin-submit')));
      await pumpFrames(tester, frames: 10);
      expect(find.text('Incorrect PIN'), findsOneWidget);
      expect(find.text('ON HAND'), findsNothing);

      // Manager PIN unlocks the dialog.
      await tester.enterText(find.byKey(const Key('pin-field')), '2222');
      await tester.tap(find.byKey(const Key('pin-submit')));
      await pumpFrames(tester, frames: 16);
      expect(find.text('Manager PIN Required'), findsNothing);
      expect(find.text('ON HAND'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets('void / refund on a receipt asks for a manager PIN', (
    tester,
  ) async {
    useTallPhoneSurface(tester);
    late TestEnv env;
    late int saleId;
    await tester.runAsync(() async {
      env = await TestEnv.create(noIsolate: true);
      await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
      await CapitalController.instance.setStoreCash(100);
      saleId = await makeSale(env, 'Coke', 20);
      await StaffController.instance.addStaff(
        'Ana',
        500,
        8,
        posRole: Staff.roleManager,
        pinHash: PinController.hashPin('2222'),
      );
    });

    await tester.pumpWidget(
      wrapWithProviders(
        ReceiptPreviewPage(saleId: saleId, amountPaid: 20),
        env.appState,
      ),
    );
    await pumpFrames(tester, frames: 16);
    expect(find.text('VOID / REFUND'), findsOneWidget);

    await tester.tap(find.text('VOID / REFUND'));
    await pumpFrames(tester, frames: 12);
    expect(find.text('Manager PIN Required'), findsOneWidget);
    expect(find.byType(SaleReturnPage), findsNothing);

    await tester.enterText(find.byKey(const Key('pin-field')), '2222');
    await tester.tap(find.byKey(const Key('pin-submit')));
    await pumpFrames(tester, frames: 16);
    expect(find.text('Manager PIN Required'), findsNothing);
    expect(find.byType(SaleReturnPage), findsOneWidget);
    // Still nothing was refunded by the gate itself.
    final returns = await tester.runAsync(
      () => SaleReturnController.instance.getReturnsForSale(saleId),
    );
    expect(returns, isEmpty);
    expect(tester.takeException(), isNull);

    await tester.runAsync(() => env.dispose());
  });

  testWidgets(
    'Owner PIN in Settings protects staff changes and can be removed',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
      });

      // Without any PIN, adding staff opens the form directly.
      await tester.pumpWidget(
        wrapWithProviders(const Scaffold(body: StaffPage()), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      await tester.tap(find.text('ADD NEW STAFF'));
      await pumpFrames(tester, frames: 12);
      expect(find.text('Register New Staff'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await pumpFrames(tester, frames: 10);

      // Set the Owner PIN from Settings -> PIN & Roles.
      await tester.pumpWidget(
        wrapWithProviders(const Scaffold(body: SettingsPage()), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      await tester.ensureVisible(find.text('PIN & Roles'));
      await tester.pump();
      await tester.tap(find.text('PIN & Roles'));
      await pumpFrames(tester, frames: 10);
      expect(find.text('No Owner PIN yet'), findsWidgets);
      await tester.ensureVisible(find.text('SET OWNER PIN'));
      await tester.pump();
      await tester.tap(find.text('SET OWNER PIN'));
      await pumpFrames(tester, frames: 12);
      expect(find.text('Set Owner PIN'), findsOneWidget);

      // Mismatched PINs are refused.
      await tester.enterText(find.byKey(const Key('pin-new-field')), '4321');
      await tester.enterText(
        find.byKey(const Key('pin-confirm-field')),
        '4322',
      );
      await tester.tap(find.byKey(const Key('pin-save')));
      await pumpFrames(tester, frames: 6);
      expect(find.text('PINs do not match'), findsOneWidget);

      await tester.enterText(
        find.byKey(const Key('pin-confirm-field')),
        '4321',
      );
      await tester.tap(find.byKey(const Key('pin-save')));
      await pumpFrames(tester, frames: 12);
      expect(find.text('Set Owner PIN'), findsNothing);
      expect(find.text('Owner PIN is set'), findsWidgets);
      expect(find.text('CHANGE OWNER PIN'), findsOneWidget);
      expect(find.text('REMOVE OWNER PIN'), findsOneWidget);
      expect(AppPrefs.instance.ownerPinHash, PinController.hashPin('4321'));
      expect(AppPrefs.instance.ownerPinHash, isNot('4321'));

      // Adding staff now asks for the Owner PIN first.
      await tester.pumpWidget(
        wrapWithProviders(const Scaffold(body: StaffPage()), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      await tester.tap(find.text('ADD NEW STAFF'));
      await pumpFrames(tester, frames: 12);
      expect(find.text('Owner PIN Required'), findsOneWidget);
      expect(
        find.text('Enter the Owner PIN to continue: Staff & PIN settings.'),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const Key('pin-field')), '0000');
      await tester.tap(find.byKey(const Key('pin-submit')));
      await pumpFrames(tester, frames: 10);
      expect(find.text('Incorrect PIN'), findsOneWidget);
      expect(find.text('Register New Staff'), findsNothing);

      await tester.enterText(find.byKey(const Key('pin-field')), '4321');
      await tester.tap(find.byKey(const Key('pin-submit')));
      await pumpFrames(tester, frames: 14);
      expect(find.text('Register New Staff'), findsOneWidget);

      // Register a Manager with a PIN.
      await tester.enterText(find.byType(TextField).first, 'Mara');
      await tester.pump();
      await tester.tap(find.text('Manager'));
      await tester.pump();
      await tester.enterText(find.byKey(const Key('staff-pin-field')), '2468');
      await tester.pump();
      await tester.tap(find.text('Register'));
      await pumpFrames(tester, frames: 16);
      expect(find.text('Register New Staff'), findsNothing);
      expect(find.text('MANAGER'), findsOneWidget);
      expect(find.text('PIN SET'), findsOneWidget);
      final staff = await tester.runAsync(
        () => StaffController.instance.getAllStaff(),
      );
      final mara = staff!.firstWhere((s) => s.name == 'Mara');
      expect(mara.posRole, Staff.roleManager);
      expect(mara.pinHash, PinController.hashPin('2468'));

      // Removing the Owner PIN asks for it first.
      await tester.pumpWidget(
        wrapWithProviders(const Scaffold(body: SettingsPage()), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      await tester.ensureVisible(find.text('PIN & Roles'));
      await tester.pump();
      await tester.tap(find.text('PIN & Roles'));
      await pumpFrames(tester, frames: 10);
      await tester.ensureVisible(find.text('REMOVE OWNER PIN'));
      await tester.pump();
      await tester.tap(find.text('REMOVE OWNER PIN'));
      await pumpFrames(tester, frames: 12);
      expect(find.text('Owner PIN Required'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('pin-field')), '4321');
      await tester.tap(find.byKey(const Key('pin-submit')));
      await pumpFrames(tester, frames: 12);
      expect(find.text('SET OWNER PIN'), findsOneWidget);
      expect(AppPrefs.instance.ownerPinHash, isEmpty);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );
}
