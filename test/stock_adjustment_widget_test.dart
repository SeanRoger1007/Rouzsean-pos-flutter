import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rouzsean_pos/core/app_state.dart';
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/domain/capital/capital_controller.dart';
import 'package:rouzsean_pos/domain/inventory/stock_adjustment.dart';
import 'package:rouzsean_pos/domain/inventory/stock_adjustment_controller.dart';
import 'package:rouzsean_pos/domain/theme_controller.dart';
import 'package:rouzsean_pos/ui/home/store_overview_page.dart';
import 'package:rouzsean_pos/ui/inventory/inventory_page.dart';
import 'package:rouzsean_pos/ui/inventory/stock_adjustments_page.dart';
import 'package:rouzsean_pos/ui/sale/expense_report_page.dart';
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

Finder fieldWithIcon(IconData icon) =>
    find.ancestor(of: find.byIcon(icon), matching: find.byType(TextField));

void main() {
  testWidgets(
    'inventory product options open the stock adjustment dialog and record a write-off',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      late int cokeId;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        final coke = await env.addProduct(
          'Coke',
          price: 20,
          stock: 10,
          cost: 15,
        );
        cokeId = coke.id;
        await CapitalController.instance.setStoreCash(100);
      });

      await tester.pumpWidget(
        wrapWithProviders(const Scaffold(body: InventoryPage()), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      expect(find.text('Coke'), findsOneWidget);
      expect(find.text('Qty: 10'), findsOneWidget);

      // Product row -> options sheet -> Stock Adjustment.
      await tester.tap(find.text('Coke'));
      await tester.pumpAndSettle();
      expect(find.text('Choose an action'), findsOneWidget);
      expect(find.text('Stock Adjustment'), findsOneWidget);
      await tester.tap(find.text('Stock Adjustment'));
      await tester.pumpAndSettle();

      // Dialog starts as a write-off with on-hand stock and average cost.
      expect(find.text('Stock Adjustment'), findsOneWidget);
      expect(find.text('ON HAND'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('AVG. COST'), findsOneWidget);
      expect(find.text('₱15.00'), findsOneWidget);
      expect(find.text('WRITE-OFF'), findsOneWidget);
      expect(find.text('STOCK IN'), findsOneWidget);
      expect(find.text('Damaged'), findsOneWidget);
      expect(find.text('Expired'), findsOneWidget);
      expect(find.text('Lost / Missing'), findsOneWidget);
      expect(find.text('Correction'), findsOneWidget);
      expect(find.text('Other'), findsOneWidget);
      expect(find.text('Found stock'), findsNothing);

      PosButton applyButton() =>
          tester.widget<PosButton>(find.widgetWithText(PosButton, 'WRITE OFF'));
      expect(applyButton().onPressed, isNull);
      expect(find.text('₱0.00'), findsOneWidget);

      // Quantity 2 -> ₱30.00 at the ₱15 average cost.
      await tester.enterText(fieldWithIcon(Icons.numbers_rounded), '2');
      await tester.pump();
      expect(find.text('WRITE-OFF VALUE'), findsOneWidget);
      expect(find.text('₱30.00'), findsOneWidget);
      expect(find.text('Avg. cost ₱15.00 per unit'), findsOneWidget);
      expect(
        find.text('Recorded as an inventory expense; cash is not affected.'),
        findsOneWidget,
      );
      expect(applyButton().onPressed, isNotNull);

      // Pick the Expired reason and add a note.
      await tester.tap(find.text('Expired'));
      await tester.pump();
      await tester.enterText(
        fieldWithIcon(Icons.notes_rounded),
        'Rats chewed the packs',
      );
      await tester.pump();

      // WRITE OFF -> confirmation -> saved, dialog closes, stock refreshes.
      await tester.tap(find.widgetWithText(PosButton, 'WRITE OFF'));
      await tester.pumpAndSettle();
      expect(find.text('Confirm Write-off'), findsOneWidget);
      expect(
        find.textContaining(
          'Write off 2 units of Coke (Expired) worth ₱30.00?',
        ),
        findsOneWidget,
      );
      expect(
        find.textContaining('Stock will drop from 10 to 8.'),
        findsOneWidget,
      );
      expect(
        find.textContaining(
          'It is recorded as an inventory expense; cash is not affected.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(PosButton, 'Write Off'));
      await tester.pumpAndSettle();
      await pumpFrames(tester, frames: 10);

      expect(find.text('Confirm Write-off'), findsNothing);
      expect(find.text('Choose an action'), findsNothing);
      expect(find.text('Qty: 8'), findsOneWidget);

      final stock = await tester.runAsync(
        () => env.inventory.stock.getStockSumDoubleById(cokeId),
      );
      expect(stock, 8);
      final cash = await tester.runAsync(
        () => CapitalController.instance.getStoreCash(),
      );
      expect(cash, 100);
      final adjustments = await tester.runAsync(
        () => StockAdjustmentController.instance.getAllAdjustments(),
      );
      expect(adjustments!.length, 1);
      final a = adjustments.single;
      expect(a.productId, cokeId);
      expect(a.isRemoval, isTrue);
      expect(a.quantity, 2);
      expect(a.unitCost, closeTo(15, 0.0001));
      expect(a.totalCost, closeTo(30, 0.0001));
      expect(a.reason, StockAdjustment.reasonExpired);
      expect(a.note, 'Rats chewed the packs');
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'over-removal is blocked and stock in by piece adds a pack fraction without confirmation',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      late int piattosId;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        final piattos = await env.addProduct(
          'Piattos',
          price: 60,
          stock: 2,
          cost: 45,
          isPack: true,
          piecesPerPack: 6,
          piecePrice: 12,
        );
        piattosId = piattos.id;
        await CapitalController.instance.setStoreCash(100);
      });

      await tester.pumpWidget(
        wrapWithProviders(const Scaffold(body: InventoryPage()), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      expect(find.text('Piattos'), findsOneWidget);
      expect(find.text('2 Pk, 0 Pc'), findsOneWidget);

      await tester.tap(find.text('Piattos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Stock Adjustment'));
      await tester.pumpAndSettle();

      expect(find.text('ON HAND'), findsOneWidget);
      expect(find.text('2 pk'), findsOneWidget);
      expect(find.text('AVG. COST'), findsOneWidget);
      expect(find.text('₱45.00'), findsOneWidget);
      expect(find.text('BY PACK'), findsOneWidget);
      expect(find.text('BY PIECE'), findsOneWidget);

      // 3 packs is more than the 2 packs on hand.
      await tester.enterText(fieldWithIcon(Icons.numbers_rounded), '3');
      await tester.pump();
      expect(find.text('Not enough stock on hand'), findsWidgets);
      expect(find.text('₱135.00'), findsOneWidget);
      PosButton writeOffButton() =>
          tester.widget<PosButton>(find.widgetWithText(PosButton, 'WRITE OFF'));
      expect(writeOffButton().onPressed, isNull);

      // STOCK IN swaps the reasons and lifts the stock limit.
      await tester.tap(find.text('STOCK IN'));
      await tester.pump();
      expect(find.text('Found stock'), findsOneWidget);
      expect(find.text('Damaged'), findsNothing);
      expect(find.text('Not enough stock on hand'), findsNothing);
      expect(find.text('STOCK VALUE ADDED'), findsOneWidget);
      expect(
        find.text('Increases stock value; not counted as income or expense.'),
        findsOneWidget,
      );
      PosButton addButton() =>
          tester.widget<PosButton>(find.widgetWithText(PosButton, 'ADD STOCK'));
      expect(addButton().onPressed, isNotNull);

      // Switch to pieces: quantity resets; 1 piece is worth ₱45 / 6 = ₱7.50.
      await tester.tap(find.text('BY PIECE'));
      await tester.pump();
      expect(find.text('₱0.00'), findsOneWidget);
      expect(addButton().onPressed, isNull);
      expect(find.text('QUANTITY TO ADD (PIECES)'), findsOneWidget);
      await tester.enterText(fieldWithIcon(Icons.numbers_rounded), '1');
      await tester.pump();
      expect(find.text('₱7.50'), findsOneWidget);
      expect(find.text('Avg. cost ₱45.00 per piece'), findsOneWidget);
      expect(addButton().onPressed, isNotNull);

      // Adding stock needs no confirmation and closes the dialog.
      await tester.tap(find.widgetWithText(PosButton, 'ADD STOCK'));
      await tester.pumpAndSettle();
      await pumpFrames(tester, frames: 10);
      expect(find.text('ADD STOCK'), findsNothing);
      expect(find.text('Choose an action'), findsNothing);

      final stock = await tester.runAsync(
        () => env.inventory.stock.getStockSumDoubleById(piattosId),
      );
      expect(stock, closeTo(2 + 1 / 6, 0.000001));
      final cash = await tester.runAsync(
        () => CapitalController.instance.getStoreCash(),
      );
      expect(cash, 100);
      final stored = await tester.runAsync(
        () => StockAdjustmentController.instance.getAllAdjustments(),
      );
      expect(stored!.length, 1);
      final a = stored.single;
      expect(a.isAddition, isTrue);
      expect(a.type, StockAdjustment.typeAdd);
      expect(a.reason, StockAdjustment.reasonFound);
      expect(a.quantity, closeTo(1 / 6, 0.000001));
      expect(a.totalCost, closeTo(7.5, 0.0001));

      // Let the "Added" toast clear so it no longer floats over the bottom bar.
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();

      // History page opens from the inventory bottom bar.
      await tester.tap(find.byTooltip('Stock adjustments'));
      await tester.pumpAndSettle();
      expect(find.text('Stock Adjustments'), findsOneWidget);
      expect(find.text('STOCK ADDED'), findsOneWidget);
      expect(find.text('WRITTEN OFF'), findsOneWidget);
      expect(find.text('₱0.00'), findsOneWidget);
      expect(find.text('₱7.50'), findsOneWidget);
      expect(find.text('Piattos'), findsOneWidget);
      expect(find.text('1 pc • Found stock'), findsOneWidget);
      expect(find.text('+₱7.50'), findsOneWidget);
      expect(find.text('1 record'), findsOneWidget);
      expect(find.text('0 records'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'expense report lists write-offs and the history page totals them',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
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
        final controller = StockAdjustmentController.instance;
        await controller.adjust(
          productId: coke.id,
          type: StockAdjustment.typeRemove,
          quantity: 2,
          reason: StockAdjustment.reasonExpired,
          note: 'Leaked',
        );
        await controller.adjust(
          productId: sprite.id,
          type: StockAdjustment.typeAdd,
          quantity: 5,
          reason: StockAdjustment.reasonFound,
        );
      });

      final today = DateTimeStrategy.now();
      await tester.pumpWidget(
        wrapWithProviders(
          ExpenseReportPage(start: today, end: today),
          env.appState,
        ),
      );
      await pumpFrames(tester, frames: 12);
      expect(find.text('STOCK WRITE-OFFS'), findsOneWidget);
      expect(find.text('Coke (Expired)'), findsOneWidget);
      // Stock-in corrections are not expenses.
      expect(find.text('Sprite (Found stock)'), findsNothing);
      // Restock 10 x ₱15 + 5 x ₱10 = ₱200, plus ₱30 written off = ₱230.
      expect(find.text('₱230.00'), findsOneWidget);
      expect(find.text('₱30.00'), findsOneWidget);

      // The note icon opens the write-off note.
      await tester.tap(find.byIcon(Icons.info_outline));
      await tester.pumpAndSettle();
      expect(find.text('Note'), findsOneWidget);
      expect(find.text('Leaked'), findsOneWidget);
      await tester.tap(find.text('Close'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        wrapWithProviders(const StockAdjustmentsPage(), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      expect(find.text('WRITTEN OFF'), findsOneWidget);
      expect(find.text('STOCK ADDED'), findsOneWidget);
      expect(find.text('₱30.00'), findsOneWidget);
      expect(find.text('₱50.00'), findsOneWidget);
      expect(find.text('Coke'), findsOneWidget);
      expect(find.text('2 • Expired'), findsOneWidget);
      expect(find.text('−₱30.00'), findsOneWidget);
      expect(find.text('Leaked'), findsOneWidget);
      expect(find.text('Sprite'), findsOneWidget);
      expect(find.text('5 • Found stock'), findsOneWidget);
      expect(find.text('+₱50.00'), findsOneWidget);
      expect(find.text('HISTORY'), findsOneWidget);
      expect(find.text('1 record'), findsNWidgets(2));
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'the dashboard counts write-offs as expenses and subtracts them from profit',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        final coke = await env.addProduct(
          'Coke',
          price: 20,
          stock: 10,
          cost: 15,
        );
        await StockAdjustmentController.instance.adjust(
          productId: coke.id,
          type: StockAdjustment.typeRemove,
          quantity: 2,
          reason: StockAdjustment.reasonDamaged,
        );
      });

      await tester.pumpWidget(
        wrapWithProviders(const StoreOverviewPage(), env.appState),
      );
      await pumpFrames(tester, frames: 20);

      // No sales today: restock 10 x ₱15 = ₱150 plus ₱30 written off.
      expect(find.text('₱180.00'), findsOneWidget);
      expect(find.text('₱-30.00'), findsOneWidget);
      // 8 units left at ₱20 retail.
      expect(find.text('₱160.00'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );
}
