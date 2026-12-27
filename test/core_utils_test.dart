import 'package:flutter_test/flutter_test.dart';
import 'package:rouzsean_pos/core/date_time_strategy.dart';
import 'package:rouzsean_pos/core/formatters.dart';
import 'package:rouzsean_pos/domain/inventory/line_item.dart';
import 'package:rouzsean_pos/domain/inventory/product.dart';

void main() {
  group('formatters', () {
    test('peso and fixed2 format with two decimals', () {
      expect(peso(12.5), '₱12.50');
      expect(peso(0), '₱0.00');
      expect(fixed2(3), '3.00');
    });

    test('formatQty shows integers as-is and fractions with two decimals', () {
      expect(formatQty(2), '2');
      expect(formatQty(1.5), '1.50');
      expect(formatQty(1 / 3), '0.33');
    });
  });

  group('DateTimeStrategy', () {
    test('now() returns Philippine wall-clock time flagged as UTC', () {
      final expected = DateTime.now().toUtc().add(const Duration(hours: 8));
      final diff = DateTimeStrategy.now().difference(expected).inSeconds.abs();
      expect(diff, lessThanOrEqualTo(2));
    });

    test('SQL date and AM/PM formatting', () {
      expect(
        DateTimeStrategy.getSQLDateFormat(DateTime.utc(2026, 1, 5)),
        '2026-01-05',
      );
      expect(
        DateTimeStrategy.formatDate(
          DateTime.utc(2026, 1, 5, 14, 5, 9),
          DateTimeStrategy.sqlDateTimePattern,
        ),
        '2026-01-05 14:05:09',
      );
      expect(
        DateTimeStrategy.formatToAmPm('2026-01-05 14:05:09'),
        '2026-01-05 02:05:09 PM',
      );
      expect(
        DateTimeStrategy.clock(DateTime.utc(2026, 1, 5, 0, 0, 5)),
        '12:00:05 AM',
      );
    });

    test('formatToAmPm passes through invalid input unchanged', () {
      expect(DateTimeStrategy.formatToAmPm('not a date'), 'not a date');
    });

    test('selectable formats and custom format', () {
      expect(DateTimeStrategy.selectableFormats.first, 'yyyy-MM-dd HH:mm:ss');
      DateTimeStrategy.setCustomFormat('dd/MM/yyyy HH:mm');
      expect(DateTimeStrategy.customFormat, 'dd/MM/yyyy HH:mm');
      final now = DateTimeStrategy.now();
      expect(
        DateTimeStrategy.format('ignored'),
        DateTimeStrategy.formatDate(now, 'dd/MM/yyyy HH:mm'),
      );
      DateTimeStrategy.setCustomFormat('');
      expect(
        DateTimeStrategy.customFormat,
        'dd/MM/yyyy HH:mm',
        reason: 'empty formats are ignored',
      );
      DateTimeStrategy.setCustomFormat(DateTimeStrategy.sqlDateTimePattern);
    });
  });

  group('LineItem', () {
    final pack = Product(
      1,
      'Biscuit',
      'B1',
      60,
      isPack: true,
      piecesPerPack: 5,
      piecePrice: 13,
    );
    final regular = Product(2, 'Water', 'W1', 18.5);

    test('regular item totals unitPrice * quantity', () {
      final line = LineItem(regular, 3);
      expect(line.id, LineItem.undefined);
      expect(line.totalPriceAtSale, closeTo(55.5, 0.0001));
      expect(line.toMap()['quantity'], '3');
      expect(line.toMap()['price'], '55.50');
    });

    test('pack piece sales convert fractions of a pack to whole pieces', () {
      final line = LineItem(pack, 2 / 5)..isPieceSale = true;
      expect(line.totalPriceAtSale, closeTo(26, 0.0001));
      expect(LineItem.piecesOf(line), 2);

      final whole = LineItem(pack, 1.5);
      expect(whole.totalPriceAtSale, closeTo(90, 0.0001));
      expect(whole.toMap()['quantity'], '1.50 Pk');
      expect(whole.toMap()['price'], '90.00');
    });

    test('addQuantity accumulates on the same line', () {
      final line = LineItem(regular, 1)..addQuantity(2);
      expect(line.quantity, 3);
    });
  });
}
