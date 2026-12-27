import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:rouzsean_pos/core/prefs.dart';
import 'package:rouzsean_pos/domain/backup_bundle.dart';
import 'package:rouzsean_pos/domain/backup_files_io.dart';
import 'package:rouzsean_pos/domain/backup_validator_io.dart';
import 'package:rouzsean_pos/domain/inventory/line_item.dart';
import 'package:rouzsean_pos/domain/sale/sale.dart';
import 'package:rouzsean_pos/services/receipt_pdf.dart';
import 'package:sqflite/sqflite.dart' as sqf;

import 'helpers/test_env.dart';

bool _isPdf(Uint8List bytes) {
  const pdfMagic = [0x25, 0x50, 0x44, 0x46]; // %PDF
  if (bytes.length < 4) return false;
  for (var i = 0; i < 4; i++) {
    if (bytes[i] != pdfMagic[i]) return false;
  }
  return true;
}

void main() {
  late TestEnv env;

  setUp(() async {
    env = await TestEnv.create();
  });

  tearDown(() async {
    await env.dispose();
  });

  test('backup bundle packs the database and settings and also reads plain db backups', () async {
    await env.addProduct('Coke', price: 20, stock: 5, cost: 15);
    final dbBytes = (await env.raw.readFileBytes())!;
    final settings = AppPrefs.instance.exportTransferableSettings();

    final zip = BackupBundle.buildZip(dbBytes: dbBytes, settings: settings);
    expect(BackupBundle.isZip(zip), isTrue);
    expect(BackupBundle.isSqlite(zip), isFalse);
    expect(zip.length, greaterThan(100));

    final parsed = BackupBundle.parse(zip);
    expect(parsed, isNotNull);
    expect(parsed!.dbBytes, dbBytes);
    expect(parsed.settings, isNotNull);
    expect(parsed.settings!['theme'], settings['theme']);
    expect(
      parsed.settings!['low_stock_threshold'],
      settings['low_stock_threshold'],
    );
    expect(parsed.settings!['receipt_address'], settings['receipt_address']);
    expect(parsed.settings!['receipt_phone'], settings['receipt_phone']);
    expect(
      parsed.settings!['receipt_hide_phone'],
      settings['receipt_hide_phone'],
    );
    expect(parsed.settings!['date_format'], settings['date_format']);
    // Device-specific settings never travel with a backup.
    expect(parsed.settings!.containsKey('printer'), isFalse);
    expect(parsed.settings!.containsKey('sync'), isFalse);

    // A plain POS.db backup (older backups / original Android app).
    final plain = BackupBundle.parse(dbBytes);
    expect(plain, isNotNull);
    expect(plain!.dbBytes, dbBytes);
    expect(plain.settings, isNull);

    // Anything else is rejected.
    expect(BackupBundle.parse('hello world'.codeUnits), isNull);
    expect(BackupBundle.parse(<int>[]), isNull);
  });

  test(
    'backup validation accepts a real database and rejects other files',
    () async {
      await env.addProduct('Coke', price: 20, stock: 5, cost: 15);
      final valid = (await env.raw.readFileBytes())!;

      // Our own database is accepted.
      expect(await validateBackupBytes(valid), isNull);

      // Text files and empty files are not backups.
      expect(
        await validateBackupBytes(Uint8List.fromList('not a backup'.codeUnits)),
        'That file is not a Rouzsean POS backup.',
      );
      expect(
        await validateBackupBytes(Uint8List(0)),
        'That file is not a Rouzsean POS backup.',
      );

      final dir = Directory.systemTemp.createTempSync(
        'rouzsean_validate_test_',
      );
      try {
        // SQLite header followed by garbage: damaged / unreadable.
        final garbage = Uint8List(512);
        final header = 'SQLite format 3\u0000'.codeUnits;
        garbage.setRange(0, header.length, header);
        expect(await validateBackupBytes(garbage), isNotNull);

        // A SQLite database with completely different tables.
        final foreignPath = p.join(dir.path, 'foreign.db');
        var db = await sqf.openDatabase(
          foreignPath,
          options: sqf.OpenDatabaseOptions(
            version: 1,
            onCreate: (db, version) async {
              await db.execute(
                'CREATE TABLE notes (_id INTEGER PRIMARY KEY, t TEXT)',
              );
            },
          ),
        );
        await db.close();
        final foreign = Uint8List.fromList(
          await File(foreignPath).readAsBytes(),
        );
        expect(
          await validateBackupBytes(foreign),
          'That file is not a Rouzsean POS backup.',
        );

        // A copy of our database written by a newer app version.
        final newerPath = p.join(dir.path, 'newer.db');
        await File(newerPath).writeAsBytes(valid, flush: true);
        db = await sqf.openDatabase(newerPath);
        await db.execute('PRAGMA user_version = 999');
        await db.close();
        final newer = Uint8List.fromList(await File(newerPath).readAsBytes());
        expect(
          await validateBackupBytes(newer),
          'This backup was made by a newer version of the app. Update the app, then try again.',
        );
      } finally {
        try {
          dir.deleteSync(recursive: true);
        } catch (_) {}
      }
    },
  );

  test('restoring a backup keeps a safety copy of the replaced data', () async {
    final coke = await env.addProduct('Coke', price: 20, stock: 5, cost: 15);
    final backup = (await env.raw.readFileBytes())!;
    // Data created after the backup: not in the backup file.
    await env.addProduct('Sprite', price: 15, stock: 3, cost: 10);
    expect(
      (await env.inventory.productCatalog.getAllProduct())
          .map((p) => p.name)
          .toSet(),
      {'Coke', 'Sprite'},
    );

    expect(await env.raw.overwriteWithBytes(backup), isTrue);

    // The database is back to the backup snapshot...
    var products = await env.inventory.productCatalog.getAllProduct();
    expect(products.map((p) => p.name).toList(), ['Coke']);
    expect(products.single.id, coke.id);
    expect(await env.inventory.stock.getStockSumDoubleById(coke.id), 5);

    // ...and the data that was replaced is kept in the backups folder.
    final safetyPath = env.raw.lastSafetyCopyPath;
    expect(safetyPath, isNotNull);
    final safetyFile = File(safetyPath!);
    expect(safetyFile.existsSync(), isTrue);
    expect(p.dirname(safetyPath), p.join(env.dir.path, 'backups'));
    expect(p.basename(safetyPath), startsWith('POS_before_restore_'));
    final safetyBytes = await safetyFile.readAsBytes();
    expect(
      String.fromCharCodes(safetyBytes).contains('Sprite'),
      isTrue,
      reason: 'safety copy keeps the data from before the restore',
    );
  });

  test(
    'daily auto backups write one copy per day and keep the newest copies',
    () async {
      final dir = Directory.systemTemp.createTempSync('rouzsean_autobackup_');
      try {
        final dbPath = p.join(dir.path, 'POS.db');
        final bytes = Uint8List.fromList([1, 2, 3, 4]);
        String? first;
        for (var day = 1; day <= 9; day++) {
          final result = await writeAutoBackup(
            dbPath: dbPath,
            bytes: bytes,
            dateStr: '2026-12-0$day',
            keep: 7,
          );
          if (day == 1) first = result;
        }
        final autoDir = Directory(p.join(dir.path, 'backups', 'auto'));
        final names =
            autoDir
                .listSync()
                .whereType<File>()
                .map((f) => p.basename(f.path))
                .toList()
              ..sort();
        expect(names.length, 7);
        expect(names.first, 'POS_auto_2026-12-03.db');
        expect(names.last, 'POS_auto_2026-12-09.db');

        // A second run on the same day does not write another copy.
        final again = await writeAutoBackup(
          dbPath: dbPath,
          bytes: bytes,
          dateStr: '2026-12-09',
          keep: 7,
        );
        expect(again, isNull);
        expect(autoDir.listSync().whereType<File>().length, 7);
        expect(first, isNotNull);

        // Restore safety copies are pruned the same way.
        for (var i = 1; i <= 3; i++) {
          await writeRestoreSafetyCopy(
            dbPath: dbPath,
            bytes: bytes,
            timestamp: '2026122${i}_10000$i',
            keep: 2,
          );
        }
        final backupsDir = Directory(p.join(dir.path, 'backups'));
        final safetyNames =
            backupsDir
                .listSync()
                .whereType<File>()
                .map((f) => p.basename(f.path))
                .where((name) => name.startsWith('POS_before_restore_'))
                .toList()
              ..sort();
        expect(safetyNames.length, 2);
        expect(safetyNames.first, 'POS_before_restore_20261222_100002.db');
        expect(safetyNames.last, 'POS_before_restore_20261223_100003.db');
      } finally {
        try {
          dir.deleteSync(recursive: true);
        } catch (_) {}
      }
    },
  );

  test(
    'transferable settings move to a new device without device-specific prefs',
    () async {
      final prefs = AppPrefs.instance;
      await prefs.savePrinter('AA:BB:CC', 'Thermal');
      prefs.syncMode = 'MAIN';
      prefs.syncServerIp = '192.168.1.50';
      prefs.theme = AppPrefs.themeDark;
      prefs.lowStockThreshold = 7;
      prefs.receiptAddress = 'Pob 4 Calatagan';
      prefs.receiptPhone = '09170000000';
      prefs.receiptHidePhone = true;
      prefs.dateFormat = 'dd/MM/yyyy HH:mm';

      final exported = prefs.exportTransferableSettings();
      expect(exported, {
        'theme': AppPrefs.themeDark,
        'low_stock_threshold': 7,
        'receipt_address': 'Pob 4 Calatagan',
        'receipt_phone': '09170000000',
        'receipt_hide_phone': true,
        'date_format': 'dd/MM/yyyy HH:mm',
      });

      // Simulate the new device: different values, no printer, sync off.
      await prefs.forgetPrinter();
      prefs.syncMode = 'OFF';
      prefs.syncServerIp = '';
      prefs.theme = AppPrefs.themeLight;
      prefs.lowStockThreshold = 10;
      prefs.receiptAddress = 'Old';
      prefs.receiptPhone = '000';
      prefs.receiptHidePhone = false;
      prefs.dateFormat = 'yyyy-MM-dd HH:mm:ss';

      await prefs.applyTransferableSettings({
        ...exported,
        // Unknown keys and wrong types are ignored.
        'printer_address': '11:22:33',
        'sync_mode': 'MAIN',
      });
      expect(prefs.theme, AppPrefs.themeDark);
      expect(prefs.lowStockThreshold, 7);
      expect(prefs.receiptAddress, 'Pob 4 Calatagan');
      expect(prefs.receiptPhone, '09170000000');
      expect(prefs.receiptHidePhone, isTrue);
      expect(prefs.dateFormat, 'dd/MM/yyyy HH:mm');
      expect(prefs.printerAddress, isNull);
      expect(prefs.syncMode, 'OFF');

      // Malformed values never overwrite good settings.
      await prefs.applyTransferableSettings({
        'theme': 'dark',
        'low_stock_threshold': -5,
        'receipt_address': 123,
        'receipt_hide_phone': 'yes',
        'date_format': '',
      });
      expect(prefs.theme, AppPrefs.themeDark);
      expect(prefs.lowStockThreshold, 7);
      expect(prefs.receiptAddress, 'Pob 4 Calatagan');
      expect(prefs.receiptHidePhone, isTrue);
      expect(prefs.dateFormat, 'dd/MM/yyyy HH:mm');
    },
  );

  test('receipt PDFs are generated for 58 mm and 80 mm paper', () async {
    final coke = await env.addProduct('Coke', price: 20, stock: 10, cost: 15);
    final line = LineItem(coke, 2)..priceAtSale = 20;
    final sale =
        Sale.full(
            7,
            '2026-12-27 10:00:00',
            '2026-12-27 10:05:00',
            'ENDED',
            'CASH',
            'Owner',
            [line],
          )
          ..paidTotal = 36
          ..discount = 4;

    ReceiptPdfData data({bool utang = false}) => ReceiptPdfData(
      sale: sale,
      amountPaid: utang ? 36 : 50,
      isUtang: utang,
      customerName: utang ? 'Aling Nena' : null,
      balanceAfter: utang ? 76 : null,
      refundedTotal: 0,
      address: 'Pob 4 Calatagan Batangas',
      phone: '09270727160',
      hidePhone: false,
    );

    final pdf58 = await buildReceiptPdf(
      data(),
      format: receiptPaperFormat('58'),
    );
    expect(_isPdf(pdf58), isTrue);
    expect(pdf58.length, greaterThan(500));
    expect(
      receiptPaperFormat('58').width,
      lessThan(receiptPaperFormat('80').width),
    );

    final pdf80 = await buildReceiptPdf(
      data(),
      format: receiptPaperFormat('80'),
    );
    expect(_isPdf(pdf80), isTrue);

    // Utang, voided and refunded receipts build too.
    final utangPdf = await buildReceiptPdf(
      data(utang: true),
      format: receiptPaperFormat('80'),
    );
    expect(_isPdf(utangPdf), isTrue);
    sale.voided = true;
    final voidPdf = await buildReceiptPdf(
      ReceiptPdfData(
        sale: sale,
        amountPaid: 36,
        isUtang: false,
        refundedTotal: 36,
        address: 'Pob 4',
        phone: '0927',
        hidePhone: true,
      ),
      format: receiptPaperFormat('58'),
    );
    expect(_isPdf(voidPdf), isTrue);

    final testPage = await buildTestPagePdf(paperSize: '58');
    expect(_isPdf(testPage), isTrue);
    expect(_isPdf(await buildTestPagePdf(paperSize: '80')), isTrue);
  });
}
