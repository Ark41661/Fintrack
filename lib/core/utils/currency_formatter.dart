import 'package:intl/intl.dart';

final _idrFormat = NumberFormat.currency(
  locale: 'id_ID',
  symbol: 'Rp ',
  decimalDigits: 0,
);

String formatCurrency(double amount) => _idrFormat.format(amount);

final _idrNoSymbol = NumberFormat.currency(locale: 'id_ID', symbol: '', decimalDigits: 0);
String formatRupiahNoSymbol(double amount) => _idrNoSymbol.format(amount).trim();

String formatRupiah(double amount, {bool hideSymbol = false, bool compact = false}) {
  if (amount.isNaN) return hideSymbol ? '0' : 'Rp 0';
  if (compact && amount.abs() >= 1000000) {
    final m = (amount / 1000000).toStringAsFixed(1).replaceAll('.0', '');
    return hideSymbol ? '$m jt' : 'Rp $m jt';
  }
  final formatted = NumberFormat.decimalPattern('id_ID').format(amount.round());
  return hideSymbol ? formatted : 'Rp $formatted';
}

String formatCompactCurrency(double amount) {
  if (amount.abs() >= 1000000000) {
    final b = (amount / 1000000000).toStringAsFixed(1).replaceAll('.0', '');
    return 'Rp $b M';
  }
  if (amount.abs() >= 1000000) {
    final m = (amount / 1000000).toStringAsFixed(1).replaceAll('.0', '');
    return 'Rp $m jt';
  }
  if (amount.abs() >= 1000) {
    final k = (amount / 1000).toStringAsFixed(0);
    return 'Rp $k rb';
  }
  return formatCurrency(amount);
}

/// Backwards compat for existing calls
String formatRupiahNoSymbolDouble(double v) => formatRupiah(v, hideSymbol: true);
