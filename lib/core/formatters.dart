/// Small formatting helpers shared across the UI (mirrors the
/// `String.format(Locale.US, ...)` calls in the original app).
// `value == 0` also catches -0.0 (from negating a zero refund) so it never
// prints as "₱-0.00".
String peso(num value) => '₱${(value == 0 ? 0 : value).toStringAsFixed(2)}';

String fixed2(num value) => value.toStringAsFixed(2);

/// `1` for whole numbers, `1.25` otherwise (mirrors the original quantity
/// formatting used on receipts and reports).
String formatQty(double qty) => qty == qty.truncateToDouble()
    ? qty.toInt().toString()
    : qty.toStringAsFixed(2);

String formatHours(double hours) => '${hours.toStringAsFixed(1)} hrs';
