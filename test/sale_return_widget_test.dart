import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rouzsean_pos/core/app_state.dart';
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/inventory/product.dart';
import 'package:rouzsean_pos/domain/sale/register.dart';
import 'package:rouzsean_pos/domain/sale/sale_ledger.dart';
import 'package:rouzsean_pos/domain/sale/sale_return_controller.dart';
import 'package:rouzsean_pos/domain/theme_controller.dart';
import 'package:rouzsean_pos/domain/utang/customer_controller.dart';
import 'package:rouzsean_pos/ui/sale/receipt_preview_page.dart';
import 'package:rouzsean_pos/ui/sale/report_page.dart';
import 'package:rouzsean_pos/ui/sale/sale_return_page.dart';
import 'package:rouzsean_pos/ui/widgets/common.dart';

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

/// Rings up a cash/gcash/utang sale for today the way checkout does and
/// returns its id and total.
Future<(int, double)> ringUp(
  List<(Product, double)> items, {
  String method = 'CASH',
}) async {
  final register = Register.instance;
  final sale = await register.initiateSale(DateTimeStrategy.getCurrentTime());
  for (final item in items) {
    await register.addItem(item.$1, item.$2);
  }
  sale.paymentMethod = method;
  sale.sellerName = 'Owner';
  sale.paidTotal = sale.total;
  await register.endSale(DateTimeStrategy.getCurrentTime());
  final capital = CapitalController.instance;
  if (method == 'CASH') {
    await capital.setStoreCash(await capital.getStoreCash() + sale.total);
  } else if (method == 'GCASH') {
    await capital.setGcashBalance(await capital.getGcashBalance() + sale.total);
  }
  return (sale.id, sale.total);
}

void main() {
  testWidgets(
    'receipt options refund selected items and mark the receipt refunded',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      late int saleId;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        final coke = await env.addProduct(
          'Coke',
          price: 20,
          stock: 10,
          cost: 15,
        );
        final sprite = await env.addProduct(
          'Sprite',
          price: 15,
          stock: 5,
          cost: 10,
        );
        await CapitalController.instance.setStoreCash(100);
        // 3 x Coke (₱60) + 2 x Sprite (₱30) = ₱90.
        (saleId, _) = await ringUp([(coke, 3), (sprite, 2)]);
      });

      await tester.pumpWidget(
        wrapWithProviders(
          ReceiptPreviewPage(saleId: saleId, amountPaid: 90),
          env.appState,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('RECEIPT OPTIONS'), findsOneWidget);
      expect(find.text('VOID / REFUND'), findsOneWidget);

      await tester.tap(find.text('VOID / REFUND'));
      await tester.pumpAndSettle();

      // Void / refund screen lists the sale and its lines.
      expect(find.text('Void / Refund'), findsOneWidget);
      expect(find.text('Sale #$saleId'), findsOneWidget);
      expect(find.text('PAID'), findsOneWidget);
      expect(find.text('₱90.00'), findsOneWidget);
      expect(find.text('SELECT ITEMS TO REFUND'), findsOneWidget);
      expect(find.text('Coke'), findsOneWidget);
      expect(find.text('Sprite'), findsOneWidget);
      expect(find.text('Sold 3 • ₱20.00'), findsOneWidget);
      expect(find.text('Sold 2 • ₱15.00'), findsOneWidget);
      expect(find.text('Paid out from Cash Register'), findsOneWidget);
      expect(find.text('REFUND AMOUNT'), findsOneWidget);

      // Nothing selected: REFUND is disabled.
      PosButton refundButton() =>
          tester.widget<PosButton>(find.widgetWithText(PosButton, 'REFUND'));
      expect(refundButton().onPressed, isNull);

      // Select one Coke.
      await tester.tap(find.byTooltip('More Coke'));
      await tester.pump();
      expect(find.text('Refund −₱20.00'), findsOneWidget);
      expect(find.text('₱20.00'), findsOneWidget);
      expect(refundButton().onPressed, isNotNull);

      // Select all / clear selection.
      await tester.tap(find.text('Select all'));
      await tester.pump();
      expect(find.text('Clear selection'), findsOneWidget);
      expect(find.text('Refund −₱60.00'), findsOneWidget);
      expect(find.text('Refund −₱30.00'), findsOneWidget);
      expect(find.text('₱90.00'), findsNWidgets(2));
      await tester.tap(find.text('Clear selection'));
      await tester.pump();
      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('₱0.00'), findsOneWidget);
      expect(refundButton().onPressed, isNull);

      // Select both Sprites and give a reason.
      await tester.tap(find.byTooltip('More Sprite'));
      await tester.pump();
      await tester.tap(find.byTooltip('More Sprite'));
      await tester.pump();
      expect(find.text('Refund −₱30.00'), findsOneWidget);
      expect(find.text('₱30.00'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Reason (optional)'),
        'expired',
      );
      await tester.pump();

      // Refund -> confirmation -> back on the receipt.
      await tester.tap(find.widgetWithText(PosButton, 'REFUND'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm Refund'), findsOneWidget);
      expect(
        find.textContaining('Refund ₱30.00 for 2 x Sprite from Sale #$saleId?'),
        findsOneWidget,
      );
      expect(
        find.textContaining('₱30.00 will be taken from the Cash Register.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(PosButton, 'Refund'));
      await tester.pumpAndSettle();

      // Back on the receipt: still reprintable, now stamped REFUNDED.
      expect(find.text('RECEIPT OPTIONS'), findsOneWidget);
      expect(find.text('REFUNDED'), findsOneWidget);
      expect(find.text('-₱30.00'), findsOneWidget);
      expect(find.text('VOID / REFUND'), findsOneWidget);

      final cash = await tester.runAsync(
        () => CapitalController.instance.getStoreCash(),
      );
      expect(cash, closeTo(160, 0.0001));
      final returns = await tester.runAsync(
        () => SaleReturnController.instance.getReturnsForSale(saleId),
      );
      expect(returns!.length, 1);
      expect(returns.single.isRefund, isTrue);
      expect(returns.single.amount, closeTo(30, 0.0001));
      expect(returns.single.account, 'CASH');
      expect(returns.single.reason, 'expired');
      expect(returns.single.items.single.quantity, 2);
      expect(returns.single.items.single.amount, closeTo(30, 0.0001));
      final stored = await tester.runAsync(
        () => SaleLedger.instance.getSaleById(saleId),
      );
      expect(stored!.voided, isFalse);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'voiding the whole sale stamps the receipt and badges the report row',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      late int saleId;
      late Product coke;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
        await CapitalController.instance.setStoreCash(100);
        (saleId, _) = await ringUp([(coke, 2)]);
      });

      await tester.pumpWidget(
        wrapWithProviders(
          ReceiptPreviewPage(saleId: saleId, amountPaid: 40),
          env.appState,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('VOID / REFUND'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('VOID SALE'));
      await tester.pumpAndSettle();
      expect(find.text('Void Sale'), findsWidgets);
      expect(
        find.textContaining('Void Sale #$saleId and reverse ₱40.00?'),
        findsOneWidget,
      );
      expect(
        find.textContaining('₱40.00 will be taken from the Cash Register.'),
        findsOneWidget,
      );
      expect(find.textContaining('This cannot be undone.'), findsOneWidget);
      await tester.tap(find.widgetWithText(PosButton, 'Void Sale'));
      await tester.pumpAndSettle();

      // The receipt is stamped VOIDED and offers no further adjustments.
      expect(find.text('RECEIPT OPTIONS'), findsOneWidget);
      expect(find.text('*** VOIDED ***'), findsOneWidget);
      expect(find.text('REFUNDED'), findsOneWidget);
      expect(find.text('-₱40.00'), findsOneWidget);
      expect(find.text('VOID / REFUND'), findsNothing);

      final cash = await tester.runAsync(
        () => CapitalController.instance.getStoreCash(),
      );
      expect(cash, closeTo(100, 0.0001));
      final stock = await tester.runAsync(
        () => env.inventory.stock.getStockSumDoubleById(coke.id),
      );
      expect(stock, 10);
      final returns = await tester.runAsync(
        () => SaleReturnController.instance.getReturnsForSale(saleId),
      );
      expect(returns!.single.isVoid, isTrue);
      expect(returns.single.amount, closeTo(40, 0.0001));

      // The sale stays in the receipt history, badged VOID with a ₱0 total.
      await tester.pumpWidget(
        wrapWithProviders(const ReportPage(), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      expect(find.text('Coke'), findsOneWidget);
      expect(find.text('VOID'), findsOneWidget);
      expect(find.text('₱0.00'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'an utang refund cannot reverse more than the customer still owes',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      late int saleId;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        final coke = await env.addProduct(
          'Coke',
          price: 20,
          stock: 10,
          cost: 15,
        );
        final customers = CustomerController.instance;
        final nena = (await customers.addCustomer('Aling Nena', ''))!;
        (saleId, _) = await ringUp([(coke, 2)], method: 'UTANG');
        // ₱40 charged on utang, then ₱30 paid back: only ₱10 is still owed.
        await customers.recordCharge(
          customerId: nena.id,
          saleId: saleId,
          amount: 40,
        );
        await customers.recordPayment(
          customerId: nena.id,
          amount: 30,
          account: 'CASH',
        );
      });

      await tester.pumpWidget(
        wrapWithProviders(SaleReturnPage(saleId: saleId), env.appState),
      );
      await tester.pumpAndSettle();

      expect(find.text('Void / Refund'), findsOneWidget);
      expect(find.text('Customer: Aling Nena'), findsOneWidget);
      expect(find.text("Deducted from Aling Nena's utang"), findsOneWidget);

      PosButton refundButton() =>
          tester.widget<PosButton>(find.widgetWithText(PosButton, 'REFUND'));
      OutlinedButton voidButton() => tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text('VOID SALE'),
          matching: find.byType(OutlinedButton),
        ),
      );

      // Selecting one Coke (₱20) is already more than the ₱10 still owed.
      await tester.tap(find.byTooltip('More Coke'));
      await tester.pump();
      expect(find.text('Aling Nena only owes ₱10.00 now'), findsOneWidget);
      expect(find.text('₱20.00'), findsOneWidget);
      expect(refundButton().onPressed, isNull);
      expect(voidButton().onPressed, isNull);

      // Clearing the selection lifts the warning, but REFUND stays disabled
      // because nothing is selected.
      await tester.tap(find.byTooltip('Less Coke'));
      await tester.pump();
      expect(find.text('Aling Nena only owes ₱10.00 now'), findsNothing);
      expect(refundButton().onPressed, isNull);

      // Nothing was written to the ledger by the blocked attempts.
      final entries = await tester.runAsync(
        () => CustomerController.instance.getEntries(1),
      );
      expect(entries!.length, 2, reason: 'charge + payment only');
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );
}
