import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rouzsean_pos/core/app_state.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/inventory/product.dart';
import 'package:rouzsean_pos/domain/sale/register.dart';
import 'package:rouzsean_pos/domain/sale/sale_ledger.dart';
import 'package:rouzsean_pos/domain/theme_controller.dart';
import 'package:rouzsean_pos/domain/utang/customer_controller.dart';
import 'package:rouzsean_pos/ui/sale/checkout_page.dart';
import 'package:rouzsean_pos/ui/utang/utang_page.dart';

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

void main() {
  testWidgets(
    'checkout charges an utang sale to a customer and shows the utang receipt',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      late Product product;
      late int saleId;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        product = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
        await CapitalController.instance.setStoreCash(100);
        final customers = CustomerController.instance;
        final nena = (await customers.addCustomer('Aling Nena', '0917'))!;
        // An older charge (a sale id that does not collide with the new sale).
        await customers.recordCharge(
          customerId: nena.id,
          saleId: 900,
          amount: 30,
        );
        final register = Register.instance;
        final sale = await register.initiateSale('2026-01-05 09:00:00');
        saleId = sale.id;
        await register.addItem(product, 2); // ₱40.00
      });

      await tester.pumpWidget(
        wrapWithProviders(const CheckoutPage(), env.appState),
      );
      await tester.pumpAndSettle();

      // The UTANG tile is offered next to CASH and GCASH.
      expect(find.text('UTANG'), findsOneWidget);
      expect(find.text('Charge to a customer account'), findsOneWidget);

      // No customer selected yet, so the picker opens automatically.
      await tester.tap(find.text('UTANG'));
      await tester.pumpAndSettle();
      expect(find.text('Select Customer'), findsOneWidget);
      expect(find.text('Aling Nena'), findsOneWidget);
      await tester.tap(find.text('Aling Nena'));
      await tester.pumpAndSettle();

      // Checkout shows the customer and the resulting balance (30 + 40 = 70).
      expect(find.text('Select Customer'), findsNothing);
      expect(find.text('Aling Nena'), findsOneWidget);
      expect(find.text('Utang now: ₱30.00'), findsOneWidget);
      expect(find.text('New utang balance'), findsOneWidget);
      expect(find.text('Includes this ₱40.00 sale'), findsOneWidget);
      expect(find.text('₱70.00'), findsOneWidget);
      expect(find.text('Change:'), findsNothing);

      // Charge -> utang confirmation -> receipt preview with customer details.
      await tester.tap(find.text('CHARGE'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm Utang'), findsOneWidget);
      expect(find.text("Charge ₱40.00 to Aling Nena's utang?"), findsOneWidget);
      await tester.tap(find.text('Charge'));
      await tester.pumpAndSettle();

      expect(find.text('RECEIPT OPTIONS'), findsOneWidget);
      expect(find.text('UTANG'), findsOneWidget);
      expect(find.text('CUSTOMER'), findsOneWidget);
      expect(find.text('Aling Nena'), findsOneWidget);
      expect(find.text('UTANG BALANCE'), findsOneWidget);
      expect(find.text('₱70.00'), findsOneWidget);
      expect(find.text('CHANGE'), findsNothing);

      // Side effects: sale stored as UTANG, stock deducted, no cash touched,
      // and the sale was charged to the customer's utang.
      final customers = CustomerController.instance;
      final capital = CapitalController.instance;
      expect(Register.instance.hasSale, isFalse);
      expect(await env.inventory.stock.getStockSumDoubleById(product.id), 8);
      expect(await capital.getStoreCash(), closeTo(100, 0.0001));
      expect(await capital.getGcashBalance(), closeTo(0, 0.0001));
      final sale = await SaleLedger.instance.getSaleById(saleId);
      expect(sale!.paymentMethod, 'UTANG');
      final accounts = await customers.getAccounts();
      expect(accounts.single.balance, closeTo(70, 0.0001));
      expect(
        (await customers.getEntries(accounts.single.customer.id)).length,
        2,
      );
      expect(await customers.getChargeForSale(saleId), isNotNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets('utang page lists customers and records a payment', (
    tester,
  ) async {
    useTallPhoneSurface(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await TestEnv.create(noIsolate: true);
      final customers = CustomerController.instance;
      final nena = (await customers.addCustomer('Aling Nena', '0917'))!;
      await customers.recordCharge(customerId: nena.id, saleId: 5, amount: 150);
      await customers.addCustomer('Ben', '');
    });

    await tester.pumpWidget(
      wrapWithProviders(const Scaffold(body: UtangPage()), env.appState),
    );
    await pumpFrames(tester, frames: 12);

    expect(find.text('Utang Ledger'), findsOneWidget);
    expect(find.text('TOTAL OUTSTANDING UTANG'), findsOneWidget);
    expect(find.text('1 customer with unpaid utang'), findsOneWidget);
    expect(find.text('Aling Nena'), findsOneWidget);
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text('UTANG'), findsOneWidget);
    expect(find.text('CLEAR'), findsOneWidget);

    // Open the customer's utang detail.
    await tester.tap(find.text('Aling Nena'));
    await tester.pumpAndSettle();
    expect(find.text('Customer Utang'), findsOneWidget);
    expect(find.text('OUTSTANDING BALANCE'), findsOneWidget);
    expect(find.text('₱150.00'), findsWidgets);
    expect(find.text('Utang charge'), findsOneWidget);
    expect(find.textContaining('Sale #5'), findsOneWidget);
    expect(find.text('+₱150.00'), findsOneWidget);

    // Record a payment: overpaying is rejected, a partial payment is kept.
    await tester.tap(find.text('RECORD PAYMENT'));
    await tester.pumpAndSettle();
    expect(find.text('Record Payment'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '0.00'), '200');
    await tester.pump();
    expect(find.text('Exceeds balance'), findsOneWidget);
    await tester.tap(find.text('SAVE PAYMENT'));
    await tester.pumpAndSettle();
    expect(find.text('Amount exceeds the utang balance'), findsOneWidget);
    expect(
      find.text('Record Payment'),
      findsOneWidget,
      reason: 'dialog stays open on invalid input',
    );
    expect(await CapitalController.instance.getStoreCash(), 0);

    await tester.enterText(find.widgetWithText(TextField, '0.00'), '50');
    await tester.pump();
    expect(find.text('Remaining utang'), findsOneWidget);
    expect(find.text('₱100.00'), findsOneWidget);
    await tester.tap(find.text('SAVE PAYMENT'));
    await tester.pumpAndSettle();

    // Dialog closed and the detail refreshed: 150 - 50 = 100 outstanding.
    expect(find.text('Record Payment'), findsNothing);
    expect(find.text('Payment recorded'), findsOneWidget);
    expect(find.text('Payment received'), findsOneWidget);
    expect(find.text('-₱50.00'), findsOneWidget);
    expect(
      await CapitalController.instance.getStoreCash(),
      closeTo(50, 0.0001),
    );
    expect(
      await CustomerController.instance.getTotalOutstanding(),
      closeTo(100, 0.0001),
    );

    // Back on the list the summary reflects the remaining utang.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    expect(find.text('Utang Ledger'), findsOneWidget);
    expect(find.text('1 customer with unpaid utang'), findsOneWidget);
    expect(find.text('₱100.00'), findsNWidgets(2));

    await tester.runAsync(() => env.dispose());
  });

  testWidgets('add customer form validates the name and adds the customer', (
    tester,
  ) async {
    useTallPhoneSurface(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await TestEnv.create(noIsolate: true);
    });

    await tester.pumpWidget(
      wrapWithProviders(const Scaffold(body: UtangPage()), env.appState),
    );
    await pumpFrames(tester, frames: 10);
    expect(find.text('No customers yet'), findsOneWidget);

    await tester.tap(find.text('Add Customer'));
    await tester.pumpAndSettle();
    expect(find.text('New utang (credit) account'), findsOneWidget);

    // An empty name is rejected and the dialog stays open.
    await tester.tap(find.text('ADD'));
    await tester.pumpAndSettle();
    expect(find.text('Please enter customer name'), findsOneWidget);
    expect(find.text('New utang (credit) account'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'e.g. Aling Nena'),
      'Mang Tonyo',
    );
    await tester.enterText(
      find.widgetWithText(TextField, '09xx xxx xxxx'),
      '0917 555 0100',
    );
    await tester.tap(find.text('ADD'));
    await tester.pumpAndSettle();

    expect(find.text('New utang (credit) account'), findsNothing);
    expect(find.text('Mang Tonyo'), findsOneWidget);
    expect(find.text('0917 555 0100'), findsOneWidget);
    expect(find.text('CLEAR'), findsOneWidget);
    final accounts = await CustomerController.instance.getAccounts();
    expect(accounts.single.customer.name, 'Mang Tonyo');
    expect(accounts.single.customer.phone, '0917 555 0100');

    await tester.runAsync(() => env.dispose());
  });
}
