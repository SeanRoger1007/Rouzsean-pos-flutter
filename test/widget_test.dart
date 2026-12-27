import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rouzsean_pos/core/app_state.dart';
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/inventory/product.dart';
import 'package:rouzsean_pos/domain/sale/register.dart';
import 'package:rouzsean_pos/domain/theme_controller.dart';
import 'package:rouzsean_pos/ui/home/store_overview_page.dart';
import 'package:rouzsean_pos/ui/main_shell.dart';
import 'package:rouzsean_pos/ui/sale/checkout_page.dart';
import 'package:rouzsean_pos/ui/sale/report_page.dart';
import 'package:rouzsean_pos/ui/sale/sale_page.dart';

import 'helpers/test_env.dart';

/// Gives the widget tests a tall phone-sized viewport so the POS screens fit
/// without scrolling.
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

/// Bounded pump: MainShell hosts the clock widget, whose periodic timer would
/// keep `pumpAndSettle` running forever.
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
    'MainShell boots, alerts about low loading balances, and navigates pages',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      // Opening the database touches the file system, so it must run outside the
      // fake-async zone; afterwards queries complete via normal pumps.
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        final drinksId = await env.inventory.productCatalog.addCategory(
          'Drinks',
          color: '#3F51B5',
        );
        await env.inventory.productCatalog.addCategory(
          'Snacks',
          color: '#FF9800',
        );
        await env.addProduct(
          'Coke',
          price: 20,
          stock: 20,
          categoryId: drinksId,
        );
      });

      await tester.pumpWidget(
        wrapWithProviders(const MainShell(), env.appState),
      );
      await pumpFrames(tester, frames: 12);

      // Seeded loading providers start at 0 balance, so the startup alert shows.
      expect(find.text('⚠️ LOW STOCK ALERT'), findsOneWidget);
      expect(find.textContaining('Globe Balance'), findsOneWidget);
      expect(find.textContaining('Smart Balance'), findsOneWidget);

      await tester.tap(find.text('OK'));
      await pumpFrames(tester);
      expect(find.text('Store Overview'), findsWidgets);
      expect(find.text('TOTAL REVENUE'), findsOneWidget);

      // Drawer -> Inventory
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      expect(find.text('Owner: Rouzsean'), findsOneWidget);
      expect(find.text('Store: Rouzsean Variety Store'), findsOneWidget);
      await tester.tap(find.text('Inventory'));
      await pumpFrames(tester);
      expect(find.text('Add New Product'), findsOneWidget);
      expect(find.text('ALL ITEMS'), findsOneWidget);
      expect(find.text('CATEGORIES'), findsOneWidget);
      expect(
        find.textContaining('1 items'),
        findsOneWidget,
        reason: 'Drinks holds Coke',
      );
      expect(
        find.textContaining('0 items'),
        findsOneWidget,
        reason: 'Snacks is empty',
      );
      expect(
        find.text('No Category'),
        findsNothing,
        reason: 'hidden when it has no products',
      );

      // Drawer -> Finance
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      await tester.tap(find.text('Finance'));
      await pumpFrames(tester);
      expect(find.text('EXPENSE'), findsOneWidget);
      expect(find.text('INCOME'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);

      // Drawer -> Settings
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      await tester.tap(find.text('Settings'));
      await pumpFrames(tester);
      expect(find.text('Printers'), findsOneWidget);
      expect(find.text('General'), findsOneWidget);
      expect(find.text('Multi-Device Sync'), findsOneWidget);
      expect(find.text('SAVE'), findsOneWidget);

      // Expand the General section: threshold field, date format, theme toggle.
      await tester.tap(find.text('General'));
      await pumpFrames(tester);
      expect(find.text('Default Low Stock Threshold'), findsOneWidget);
      expect(find.text('Date Format'), findsOneWidget);
      expect(find.text('Theme'), findsOneWidget);

      // Drawer -> Support
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      await tester.tap(find.text('Support'));
      await pumpFrames(tester);
      expect(find.text('Terms of use'), findsOneWidget);
      expect(find.text('Privacy policy'), findsOneWidget);

      // Drawer -> Receipt (sales report)
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      await tester.tap(find.text('Receipt'));
      await pumpFrames(tester);
      expect(find.text('Daily'), findsOneWidget);
      expect(
        find.text('Total'),
        findsNWidgets(2),
        reason: 'column header + footer',
      );

      // Drawer -> Staff
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      await tester.tap(find.text('Staff'));
      await pumpFrames(tester);
      expect(find.text('ADD NEW STAFF'), findsOneWidget);

      // Drawer -> Utang ledger
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      await tester.tap(find.text('Utang'));
      await pumpFrames(tester);
      expect(find.text('Utang Ledger'), findsOneWidget);
      expect(find.text('No customers yet'), findsOneWidget);

      // Drawer -> Rouzsean Use
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      await tester.tap(find.text('Rouzsean Use'));
      await pumpFrames(tester);
      expect(find.text('SELECT PRODUCTS'), findsOneWidget);
      expect(find.text('PERSONAL E-LOADING'), findsOneWidget);
      expect(find.text('MONEY WITHDRAWAL'), findsOneWidget);
      expect(find.text('CONFIRM SELECTION'), findsOneWidget);
      expect(
        find.text('Coke'),
        findsOneWidget,
        reason: 'product picker lists the catalog',
      );

      // Drawer -> Loading Station
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      await tester.tap(find.text('Loading Station'));
      await pumpFrames(tester);
      expect(find.text('Loading Providers'), findsOneWidget);
      expect(find.text('SELL LOAD'), findsNWidgets(2));
      expect(find.text('RESTOCK'), findsNWidgets(2));
      expect(find.text('NO STOCK'), findsNWidgets(2));

      // Drawer -> Sale page lists the product under its category.
      await tester.tap(find.byIcon(Icons.menu_rounded));
      await pumpFrames(tester);
      await tester.tap(find.text('Sale').last);
      await pumpFrames(tester);
      expect(find.text('ADD PRODUCT'), findsOneWidget);
      expect(find.text('DRINKS'), findsOneWidget);
      expect(find.text('Coke'), findsOneWidget);
      expect(find.text('₱20.00'), findsOneWidget);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets('sale page adds a product to the cart and opens checkout', (
    tester,
  ) async {
    useTallPhoneSurface(tester);
    late TestEnv env;
    await tester.runAsync(() async {
      env = await TestEnv.create(noIsolate: true);
      await env.addProduct('Coke', price: 20, stock: 10);
    });

    await tester.pumpWidget(wrapWithProviders(const SalePage(), env.appState));
    await pumpFrames(tester, frames: 10);

    expect(find.text('ADD PRODUCT'), findsOneWidget);
    expect(find.text('NO CATEGORY'), findsOneWidget);
    expect(find.text('Coke'), findsOneWidget);
    expect(find.text('₱20.00'), findsOneWidget);
    expect(find.text('Go To Counter'), findsNothing);

    await tester.tap(find.text('Coke'));
    await pumpFrames(tester, frames: 10);
    expect(find.text('Go To Counter'), findsOneWidget);
    expect(find.text('1'), findsOneWidget, reason: 'cart badge shows 1');
    expect(find.textContaining('press and hold to edit'), findsOneWidget);

    await tester.tap(find.text('Go To Counter'));
    await pumpFrames(tester, frames: 14);
    expect(find.text('Checkout'), findsOneWidget);
    expect(find.text('ORDER SUMMARY'), findsOneWidget);
    expect(find.text('Coke'), findsOneWidget);
    expect(find.text('1x ₱20.0'), findsOneWidget);

    await tester.runAsync(() => env.dispose());
  });

  testWidgets(
    'checkout charges a discounted cash sale and opens the receipt preview',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      late Product product;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        product = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
        final capital = CapitalController.instance;
        await capital.setStoreCash(100);
        final register = Register.instance;
        await register.initiateSale('2026-01-05 09:00:00');
        await register.addItem(product, 2); // ₱40.00
      });

      await tester.pumpWidget(
        wrapWithProviders(const CheckoutPage(), env.appState),
      );
      await tester.pumpAndSettle();

      expect(find.text('ORDER SUMMARY'), findsOneWidget);
      expect(find.text('Coke'), findsOneWidget);
      expect(find.text('2x ₱20.0'), findsOneWidget);
      expect(find.text('₱40.00'), findsWidgets);

      // Apply a ₱5 discount -> grand total becomes ₱35.00.
      await tester.enterText(find.widgetWithText(TextField, '₱0.00'), '5');
      await tester.pumpAndSettle();
      expect(find.text('₱35.00'), findsOneWidget);

      // Select CASH to reveal the amount field, then pay with ₱50.
      await tester.tap(find.text('CASH'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Cash Received (₱)'),
        '50',
      );
      await tester.pumpAndSettle();
      expect(find.text('Change:'), findsOneWidget);
      expect(find.text('₱15.00'), findsOneWidget);

      // Charge -> confirm dialog -> receipt preview.
      await tester.tap(find.text('CHARGE'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm Payment'), findsOneWidget);
      expect(
        find.text('Are you sure you want to charge ₱35.00 via CASH?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Charge'));
      await tester.pumpAndSettle();

      expect(find.text('RECEIPT OPTIONS'), findsOneWidget);
      expect(find.text('ROUZSEAN VARIETY STORE'), findsOneWidget);
      expect(find.text('TOTAL'), findsOneWidget);
      expect(find.text('CASH'), findsOneWidget);
      expect(find.text('CHANGE'), findsOneWidget);
      expect(find.text('PRINT RECEIPT'), findsOneWidget);
      expect(find.text('DONE'), findsOneWidget);

      // The discount is kept on the receipt: TOTAL is the ₱35 charged and
      // the ₱15 change is computed from it (50 - 35), not from the ₱40 subtotal.
      expect(find.text('SUBTOTAL'), findsOneWidget);
      expect(find.text('DISCOUNT'), findsOneWidget);
      expect(find.text('-₱5.00'), findsOneWidget);
      expect(find.text('₱35.00'), findsOneWidget);
      expect(find.text('₱50.00'), findsOneWidget);
      expect(find.text('₱15.00'), findsOneWidget);
      expect(find.text('₱40.00'), findsNWidgets(2), reason: 'line + subtotal');

      // Side effects: sale ended, stock deducted, cash register increased by the total.
      final register = Register.instance;
      final capital = CapitalController.instance;
      expect(register.hasSale, isFalse);
      expect(await env.inventory.stock.getStockSumDoubleById(product.id), 8);
      expect(await capital.getStoreCash(), closeTo(135, 0.0001));
      expect(await capital.getGcashBalance(), closeTo(0, 0.0001));
      final rows = await env.db.select(
        'SELECT total, discount, paid_total FROM sale',
      );
      expect(rows.single['total'], closeTo(40, 0.0001));
      expect(rows.single['discount'], closeTo(5, 0.0001));
      expect(rows.single['paid_total'], closeTo(35, 0.0001));

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets('checkout rejects an underpayment', (tester) async {
    useTallPhoneSurface(tester);
    late TestEnv env;
    late Product product;
    await tester.runAsync(() async {
      env = await TestEnv.create(noIsolate: true);
      product = await env.addProduct('Water', price: 18.5, stock: 5);
      final register = Register.instance;
      await register.initiateSale('2026-01-05 09:00:00');
      await register.addItem(product, 1); // ₱18.50
    });
    final register = Register.instance;

    await tester.pumpWidget(
      wrapWithProviders(const CheckoutPage(), env.appState),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('CASH'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Cash Received (₱)'),
      '10',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('CHARGE'));
    await tester.pumpAndSettle();

    expect(find.text('Confirm Payment'), findsNothing);
    expect(find.text('Insufficient amount received'), findsOneWidget);
    expect(register.hasSale, isTrue, reason: 'sale must remain open');
    expect(await env.inventory.stock.getStockSumDoubleById(product.id), 5);

    await tester.runAsync(() => env.dispose());
  });

  testWidgets(
    'GCash balance dialog can be cancelled and saved without controller errors',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        await CapitalController.instance.setGcashBalance(150);
      });

      await tester.pumpWidget(
        wrapWithProviders(
          const Scaffold(body: StoreOverviewPage()),
          env.appState,
        ),
      );
      await pumpFrames(tester, frames: 12);

      // Cancel path: the route animates out after pop; the controller must
      // stay alive until the dialog is fully removed.
      await tester.tap(find.text('GCASH BALANCE'));
      await pumpFrames(tester, frames: 12);
      expect(find.text('Edit GCash Balance'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await pumpFrames(tester, frames: 16);
      expect(find.text('Edit GCash Balance'), findsNothing);
      expect(tester.takeException(), isNull);

      // Save path: parses the new balance, persists it and closes cleanly.
      await tester.tap(find.text('GCASH BALANCE'));
      await pumpFrames(tester, frames: 12);
      expect(find.text('Edit GCash Balance'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '200');
      await tester.pump();
      await tester.tap(find.text('Save'));
      await pumpFrames(tester, frames: 16);
      expect(find.text('Edit GCash Balance'), findsNothing);
      expect(tester.takeException(), isNull);

      final saved = await tester.runAsync(
        () => CapitalController.instance.getGcashBalance(),
      );
      expect(saved, closeTo(200, 0.0001));

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'sale page search filters products and clear cart empties the sale',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        await env.addProduct('Coke', price: 20, stock: 10);
        await env.addProduct('Sprite', price: 15, stock: 5);
      });

      await tester.pumpWidget(
        wrapWithProviders(const SalePage(), env.appState),
      );
      await pumpFrames(tester, frames: 10);
      expect(find.text('Coke'), findsOneWidget);
      expect(find.text('Sprite'), findsOneWidget);

      // Search narrows the grid; the add tile is hidden while searching.
      await tester.enterText(find.byKey(const Key('sale-search-field')), 'spr');
      await tester.pump();
      expect(find.text('Sprite'), findsOneWidget);
      expect(find.text('Coke'), findsNothing);
      expect(find.text('ADD PRODUCT'), findsNothing);

      // The clear button in the search field restores the full catalog.
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pump();
      expect(find.text('Coke'), findsOneWidget);
      expect(find.text('ADD PRODUCT'), findsOneWidget);

      // Add Coke, then edit its cart line through the long-press dialog.
      await tester.tap(find.text('Coke'));
      await pumpFrames(tester, frames: 10);
      expect(find.text('Go To Counter'), findsOneWidget);
      expect(find.text('1 item in cart'), findsOneWidget);
      expect(find.text('1'), findsOneWidget, reason: 'cart badge shows 1');

      await tester.longPress(find.text('Coke'));
      await pumpFrames(tester, frames: 10);
      expect(find.text('Edit Item'), findsOneWidget);
      await tester.tap(find.text('Done'));
      await pumpFrames(tester, frames: 16);
      expect(find.text('Edit Item'), findsNothing);
      expect(tester.takeException(), isNull);
      expect(find.text('Go To Counter'), findsOneWidget);

      // Clear cart asks for confirmation, then cancels the open sale.
      await tester.tap(find.byKey(const Key('sale-clear-cart')));
      await pumpFrames(tester, frames: 10);
      expect(find.text('Clear Cart?'), findsOneWidget);
      await tester.tap(find.text('Clear Cart'));
      await pumpFrames(tester, frames: 14);
      expect(find.text('Go To Counter'), findsNothing);
      expect(Register.instance.hasSale, isFalse);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'report weekly range covers Sunday to Saturday and reprint clamps change',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        final coke = await env.addProduct('Coke', price: 20, stock: 50);
        final sprite = await env.addProduct('Sprite', price: 15, stock: 50);
        final royal = await env.addProduct('Royal', price: 25, stock: 50);

        final today = DateTimeStrategy.now();
        final sunday = DateTime.utc(
          today.year,
          today.month,
          today.day,
        ).subtract(Duration(days: today.weekday % 7));
        String stamp(DateTime day, int hour, int minute) {
          String two(int n) => n.toString().padLeft(2, '0');
          return '${day.year.toString().padLeft(4, '0')}-${two(day.month)}-${two(day.day)} ${two(hour)}:${two(minute)}:00';
        }

        Future<void> completeSale(
          Product product,
          double qty,
          String start,
          String end,
        ) async {
          final register = Register.instance;
          await register.initiateSale(start);
          await register.addItem(product, qty);
          await register.endSale(end);
        }

        // Monday 09:00 and Saturday 23:30 belong to this week.
        await completeSale(
          coke,
          1,
          stamp(sunday.add(const Duration(days: 1)), 9, 0),
          stamp(sunday.add(const Duration(days: 1)), 9, 5),
        );
        await completeSale(
          sprite,
          1,
          stamp(sunday.add(const Duration(days: 6)), 23, 20),
          stamp(sunday.add(const Duration(days: 6)), 23, 30),
        );
        // Next Sunday 00:30 is the start of the following week and must not
        // leak into this week's report.
        await completeSale(
          royal,
          1,
          stamp(sunday.add(const Duration(days: 7)), 0, 20),
          stamp(sunday.add(const Duration(days: 7)), 0, 30),
        );
      });

      await tester.pumpWidget(
        wrapWithProviders(const ReportPage(), env.appState),
      );
      await pumpFrames(tester, frames: 12);

      await tester.tap(find.text('Weekly'));
      await pumpFrames(tester, frames: 12);

      expect(find.text('Coke'), findsOneWidget);
      expect(find.text('Sprite'), findsOneWidget);
      expect(
        find.text('Royal'),
        findsNothing,
        reason: 'next Sunday belongs to the following week',
      );

      // Opening a past sale passes its total as the amount paid, so the change
      // is ₱0.00 instead of a negative amount.
      await tester.tap(find.text('Coke'));
      await pumpFrames(tester, frames: 14);
      expect(find.text('RECEIPT OPTIONS'), findsOneWidget);
      expect(find.text('CHANGE'), findsOneWidget);
      expect(find.text('₱0.00'), findsOneWidget);
      expect(find.text('₱-20.00'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets('checkout ignores a negative discount', (tester) async {
    useTallPhoneSurface(tester);
    late TestEnv env;
    late Product product;
    await tester.runAsync(() async {
      env = await TestEnv.create(noIsolate: true);
      product = await env.addProduct('Coke', price: 20, stock: 10);
      final register = Register.instance;
      await register.initiateSale('2026-01-05 09:00:00');
      await register.addItem(product, 2); // ₱40.00
    });

    await tester.pumpWidget(
      wrapWithProviders(const CheckoutPage(), env.appState),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, '₱0.00'), '-5');
    await tester.pumpAndSettle();

    expect(
      find.text('₱40.00'),
      findsNWidgets(3),
      reason: 'line total, subtotal and grand total stay at ₱40.00',
    );
    expect(find.text('₱45.00'), findsNothing);

    await tester.runAsync(() => env.dispose());
  });
}
