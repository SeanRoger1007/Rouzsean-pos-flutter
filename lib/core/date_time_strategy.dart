import 'package:intl/intl.dart';

/// Global date/time helpers (port of `com.refresh.pos.domain.DateTimeStrategy`).
///
/// Like the original app, "now" is evaluated in Philippine time (Asia/Manila,
/// UTC+8, no DST) regardless of the device time zone. `now()` returns a
/// UTC-flagged [DateTime] whose fields already hold the Philippine wall-clock
/// values, so day/month arithmetic can be done directly on it.
class DateTimeStrategy {
  DateTimeStrategy._();

  static const Duration _phOffset = Duration(hours: 8);

  static const String sqlDateTimePattern = 'yyyy-MM-dd HH:mm:ss';
  static const String sqlDatePattern = 'yyyy-MM-dd';

  /// User-selectable receipt/lot date formats (see Settings screen).
  static const List<String> selectableFormats = [
    'yyyy-MM-dd HH:mm:ss',
    'dd/MM/yyyy HH:mm',
    'MM/dd/yyyy hh:mm a',
  ];

  static String _customFormat = sqlDateTimePattern;

  static void setCustomFormat(String format) {
    if (format.isNotEmpty) _customFormat = format;
  }

  static String get customFormat => _customFormat;

  /// Current Philippine wall-clock time.
  static DateTime now() => DateTime.now().toUtc().add(_phOffset);

  /// Builds a calendar date (Philippine wall-clock) from picker-style values.
  static DateTime calendarDate(int year, int month, int day) =>
      DateTime.utc(year, month, day);

  static String getCurrentTime() => formatDate(now(), sqlDateTimePattern);

  /// `yyyy-MM-dd`
  static String getSQLDateFormat(DateTime instance) =>
      formatDate(instance, sqlDatePattern);

  /// Formats "now" with the user-selected display format (used for lot dates).
  static String format(String? date) => formatDate(now(), _customFormat);

  static String formatToAmPm(String dateTimeStr) {
    try {
      final parsed = DateFormat(
        sqlDateTimePattern,
        'en_US',
      ).parseStrict(dateTimeStr);
      return DateFormat('yyyy-MM-dd hh:mm:ss a', 'en_US').format(parsed);
    } catch (_) {
      return dateTimeStr;
    }
  }

  static String formatDate(DateTime dt, String pattern) =>
      DateFormat(pattern, 'en_US').format(dt);

  static String clock(DateTime dt) =>
      DateFormat('hh:mm:ss a', 'en_US').format(dt);
}
