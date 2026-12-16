import 'finance.dart' show formatRubles;

/// Display whole numbers consistently without changing stored quantities or prices.
String formatStockNumber(num value) =>
    formatRubles(value).replaceFirst(' ₽', '');

/// Keep the original precision when a rounded field was left unchanged.
double? parseStockField(String text, double original) {
  final clean = text.trim().replaceAll(' ', '').replaceAll(',', '.');
  if (clean == original.round().toString()) return original;
  final value = double.tryParse(clean);
  return value != null && value.isFinite && value >= 0 ? value : null;
}
