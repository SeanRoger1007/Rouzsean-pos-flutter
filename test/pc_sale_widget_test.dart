import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:rouzsean_pos/core/app_state.dart';
import 'package:rouzsean_pos/core/prefs.dart';
import 'package:rouzsean_pos/domain/sale/register.dart';
import 'package:rouzsean_pos/domain/theme_controller.dart';
import 'package:rouzsean_pos/ui/sale/sale_page.dart';
import 'package:rouzsean_pos/ui/settings/printer_page.dart';
import 'package:rouzsean_pos/ui/settings/settings_page.dart';
import 'package:rouzsean_pos/ui/widgets/active_page_scope.dart';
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

final Finder _searchField = find.byKey(const Key('sale-search-field'));

String _searchText(WidgetTester tester) =>
    tester.widget<TextField>(_searchField).controller!.text;

FocusNode _searchNode(WidgetTester tester) =>
    tester.widget<TextField>(_searchField).focusNode!;

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(key);
  await tester.sendKeyUpEvent(key);
  await tester.pump();
}

void main() {
  testWidgets(
    'Enter on the Sale search adds an exact barcode match and clears the box',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        await env.addProduct('Coke', price: 20, stock: 10);
        await env.addProduct('Coke Zero', price: 22, stock: 10);
        await env.addProduct('Sprite', price: 15, stock: 5);
      });

      await tester.pumpWidget(
        wrapWithProviders(const SalePage(), env.appState),
      );
      await pumpFrames(tester, frames: 10);
      // Phones keep the keyboard closed until the box is tapped.
      expect(_searchNode(tester).hasFocus, isFalse);

      // Both barcodes contain "bc-coke", so the list shows two products; the
      // exact barcode match (Coke) wins over the single-match fallback.
      await tester.enterText(_searchField, 'bc-coke');
      await tester.pump();
      expect(find.text('Coke Zero'), findsOneWidget);
      expect(find.text('Sprite'), findsNothing);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester, frames: 12);

      final sale = Register.instance.currentSaleOrNull;
      expect(sale, isNotNull);
      expect(sale!.allLineItem.length, 1);
      expect(sale.allLineItem.single.product.name, 'Coke');
      expect(sale.allLineItem.single.quantity, 1);
      expect(sale.total, 20);
      expect(_searchText(tester), isEmpty);
      expect(find.text('Go To Counter'), findsOneWidget);
      expect(find.text('1 item in cart'), findsOneWidget);
      // The cleared box brings the whole product grid back for the next scan.
      expect(find.text('Coke Zero'), findsOneWidget);
      expect(find.text('Sprite'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'Enter adds the only visible match, and ambiguous or unknown text adds nothing',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        await env.addProduct('Coke', price: 20, stock: 10);
        await env.addProduct('Coke Zero', price: 22, stock: 10);
        await env.addProduct('Sprite', price: 15, stock: 5);
      });

      await tester.pumpWidget(
        wrapWithProviders(const Scaffold(body: SalePage()), env.appState),
      );
      await pumpFrames(tester, frames: 10);

      // "spr" leaves a single product on screen: Enter adds it.
      await tester.enterText(_searchField, 'spr');
      await tester.pump();
      expect(find.text('Sprite'), findsOneWidget);
      expect(find.text('Coke'), findsNothing);
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester, frames: 12);

      var sale = Register.instance.currentSaleOrNull;
      expect(sale, isNotNull);
      expect(sale!.allLineItem.single.product.name, 'Sprite');
      expect(_searchText(tester), isEmpty);

      // "coke" shows two products and is nobody's barcode: nothing is added
      // and the text stays so the cashier can keep typing.
      await tester.enterText(_searchField, 'coke');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester, frames: 16);
      expect(
        find.text('No exact match for "coke" — pick a product from the list'),
        findsOneWidget,
      );
      expect(_searchText(tester), 'coke');
      expect(Register.instance.currentSaleOrNull!.allLineItem.length, 1);
      expect(
        Register.instance.currentSaleOrNull!.allLineItem.single.product.name,
        'Sprite',
      );

      // Unknown text: friendly "not found" toast, cart untouched.
      await tester.enterText(_searchField, 'zzz');
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester, frames: 16);
      expect(find.text('No product found for "zzz"'), findsOneWidget);
      expect(Register.instance.currentSaleOrNull!.allLineItem.length, 1);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'desktop auto-focuses the Sale search and F2 / F4 work as shortcuts',
    (tester) async {
      useTallPhoneSurface(tester);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        await env.addProduct('Coke', price: 20, stock: 10);
        await env.addProduct('Sprite', price: 15, stock: 5);
      });

      await tester.pumpWidget(
        wrapWithProviders(const SalePage(), env.appState),
      );
      await pumpFrames(tester, frames: 12);
      // On a PC the search box is focused as soon as the Sale page appears.
      expect(_searchNode(tester).hasFocus, isTrue);

      // Tab moves focus to the scan button; F2 brings the cursor back.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await pumpFrames(tester, frames: 4);
      expect(_searchNode(tester).hasFocus, isFalse);
      await _press(tester, LogicalKeyboardKey.f2);
      await pumpFrames(tester, frames: 4);
      expect(_searchNode(tester).hasFocus, isTrue);

      // F4 with an empty cart does nothing.
      await _press(tester, LogicalKeyboardKey.f4);
      await pumpFrames(tester, frames: 14);
      expect(find.text('Checkout'), findsNothing);

      // Scan "BC-Coke" + Enter, then F4 opens the Checkout page.
      await tester.enterText(_searchField, 'BC-Coke');
      await tester.testTextInput.receiveAction(TextInputAction.search);
      await pumpFrames(tester, frames: 12);
      expect(find.text('Go To Counter'), findsOneWidget);
      expect(_searchNode(tester).hasFocus, isTrue);

      await _press(tester, LogicalKeyboardKey.f4);
      await pumpFrames(tester, frames: 16);
      expect(find.text('Checkout'), findsOneWidget);
      expect(find.text('ORDER SUMMARY'), findsOneWidget);
      expect(find.text('Coke'), findsOneWidget);
      expect(tester.takeException(), isNull);

      debugDefaultTargetPlatformOverride = null;
      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'desktop Sale page focuses the search box when its tab becomes active and releases it when hidden',
    (tester) async {
      useTallPhoneSurface(tester);
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
        await env.addProduct('Coke', price: 20, stock: 10);
      });

      Widget build(bool active) => wrapWithProviders(
        ActivePageScope(
          active: active,
          child: const Scaffold(body: SalePage()),
        ),
        env.appState,
      );

      await tester.pumpWidget(build(true));
      await pumpFrames(tester, frames: 10);
      expect(_searchNode(tester).hasFocus, isTrue);

      // Switching to another tab hides the Sale page and drops the cursor.
      await tester.pumpWidget(build(false));
      await pumpFrames(tester, frames: 6);
      expect(_searchNode(tester).hasFocus, isFalse);

      // Coming back focuses it again so the next scan lands in the box.
      await tester.pumpWidget(build(true));
      await pumpFrames(tester, frames: 6);
      expect(_searchNode(tester).hasFocus, isTrue);
      expect(tester.takeException(), isNull);

      debugDefaultTargetPlatformOverride = null;
      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'Printers page shows the PC system print options and remembers the paper size',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
      });
      AppPrefs.instance.printerPaperSize = '58';

      await tester.pumpWidget(
        wrapWithProviders(const PrinterPage(), env.appState),
      );
      await pumpFrames(tester, frames: 8);

      expect(find.text('Printers'), findsOneWidget);
      expect(find.text('System print dialog'), findsOneWidget);
      expect(find.text('Print with your system printer'), findsOneWidget);
      expect(find.text('RECEIPT PAPER SIZE'), findsOneWidget);
      expect(find.text('58 mm'), findsOneWidget);
      expect(find.text('80 mm'), findsOneWidget);
      expect(find.text('PRINT TEST PAGE'), findsOneWidget);
      expect(
        tester
            .widget<PosSegmented<String>>(find.byType(PosSegmented<String>))
            .value,
        '58',
      );

      await tester.tap(find.text('80 mm'));
      await tester.pump();
      expect(AppPrefs.instance.printerPaperSize, '80');
      expect(
        tester
            .widget<PosSegmented<String>>(find.byType(PosSegmented<String>))
            .value,
        '80',
      );

      // A freshly opened Printers page starts on the saved size.
      await tester.pumpWidget(
        wrapWithProviders(
          const PrinterPage(key: ValueKey('reopened')),
          env.appState,
        ),
      );
      await pumpFrames(tester, frames: 8);
      expect(
        tester
            .widget<PosSegmented<String>>(find.byType(PosSegmented<String>))
            .value,
        '80',
      );

      await tester.tap(find.text('58 mm'));
      await tester.pump();
      expect(AppPrefs.instance.printerPaperSize, '58');
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );

  testWidgets(
    'Settings explains the safe backup file and the PC printer options',
    (tester) async {
      useTallPhoneSurface(tester);
      late TestEnv env;
      await tester.runAsync(() async {
        env = await TestEnv.create(noIsolate: true);
      });

      await tester.pumpWidget(
        wrapWithProviders(const SettingsPage(), env.appState),
      );
      await pumpFrames(tester, frames: 8);

      expect(
        find.text('System print dialog & receipt paper size'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Database & Sync'));
      await tester.pump();
      await tester.tap(find.text('Database & Sync'));
      await pumpFrames(tester, frames: 10);

      expect(find.text('EXPORT/BACKUP DATA'), findsOneWidget);
      expect(find.text('IMPORT/RESTORE DATA'), findsOneWidget);
      expect(
        find.textContaining('Saves one backup file with your products'),
        findsOneWidget,
      );
      expect(
        find.textContaining('The backup file is checked before restoring'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      await tester.runAsync(() => env.dispose());
    },
  );
}
