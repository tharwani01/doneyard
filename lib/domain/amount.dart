import 'package:intl/intl.dart';
import 'package:intl/number_symbols.dart';

/// An exact quantity, held as whole thousandths.
///
/// Doubles would turn 1.5 + 0.1 + 0.1 + 0.1 into 1.8000000000000003.
extension type const Amount(int thousandths) {
  const Amount.whole(int value) : thousandths = value * 1000;

  static const zero = Amount(0);
  static const one = Amount.whole(1);

  /// The largest value anyone can type.
  static const max = Amount.whole(999999999);

  bool operator >=(Amount other) => thousandths >= other.thousandths;
  bool operator >(Amount other) => thousandths > other.thousandths;

  double ratioOf(Amount goal) => goal.thousandths <= 0
      ? 0
      : (thousandths / goal.thousandths).clamp(0, 1).toDouble();
}

enum AmountError { empty, notANumber, notPositive, tooLarge, tooPrecise }

/// The result of reading typed text: an [amount], or the [error] to explain.
typedef ParsedAmount = ({Amount? amount, AmountError? error});

/// Reads and writes amounts the way people in [locale] write numbers.
class AmountFormat {
  AmountFormat(String? locale) : _format = _formatFor(locale);

  final NumberFormat _format;

  NumberSymbols get _symbols => _format.symbols;

  static NumberFormat _formatFor(String? locale) {
    final known = Intl.verifiedLocale(
      locale,
      NumberFormat.localeExists,
      onFailure: (_) => 'en',
    );
    return NumberFormat.decimalPattern(known)..maximumFractionDigits = 3;
  }

  String format(Amount amount) => _format.format(amount.thousandths / 1000);

  /// The same as [format] but without thousands separators, for editing.
  String formatForEditing(Amount amount) =>
      format(amount).replaceAll(_symbols.GROUP_SEP, '');

  /// Zero is refused unless [allowZero] is set.
  ParsedAmount parse(String input, {bool allowZero = false}) {
    var text = _toAsciiDigits(input)
        .replaceAll('\u066B', '.') // Arabic decimal separator
        .replaceAll('\u066C', '') // Arabic thousands separator
        .replaceAll(RegExp(r'[\s\u00A0\u202F\u200E\u200F\u061C]'), '');
    if (text.isEmpty) return (amount: null, error: AmountError.empty);

    final decimal = _symbols.DECIMAL_SEP == ',' ? ',' : '.';
    final group = decimal == ',' ? '.' : ',';
    final grouped = RegExp(
      '^\\d{1,3}(\\$group\\d{2,3})*\\$group\\d{3}(\\$decimal\\d*)?\$',
    );
    if (grouped.hasMatch(text)) text = text.replaceAll(group, '');
    // Anything left that is a single separator is a decimal point, so a typed
    // "1,5" is one and a half whatever the phone's language is.
    text = text.replaceAll(',', '.');

    if (RegExp(r'^[-\u2212]\d*\.?\d+$').hasMatch(text)) {
      return (amount: null, error: AmountError.notPositive);
    }
    final match = RegExp(r'^(\d*)(?:\.(\d*))?$').firstMatch(text);
    final whole = match?[1] ?? '';
    final fraction = (match?[2] ?? '').replaceFirst(RegExp(r'0+$'), '');
    if (match == null || (whole.isEmpty && (match[2] ?? '').isEmpty)) {
      return (amount: null, error: AmountError.notANumber);
    }
    final significant = whole.replaceFirst(RegExp(r'^0+'), '');
    if (significant.length > 9) {
      return (amount: null, error: AmountError.tooLarge);
    }
    if (fraction.length > 3) {
      return (amount: null, error: AmountError.tooPrecise);
    }
    final value = Amount(
      (significant.isEmpty ? 0 : int.parse(significant)) * 1000 +
          (fraction.isEmpty ? 0 : int.parse(fraction.padRight(3, '0'))),
    );
    if (value.thousandths == 0 && !allowZero) {
      return (amount: null, error: AmountError.notPositive);
    }
    if (value > Amount.max) return (amount: null, error: AmountError.tooLarge);
    return (amount: value, error: null);
  }
}

/// The first digit of every script Android offers on a number keyboard.
const _zeroDigits = [
  0x0660, // Arabic
  0x06F0, // Persian and Urdu
  0x0966, // Hindi, Marathi, Nepali
  0x09E6, // Bengali
  0x0A66, // Punjabi
  0x0AE6, // Gujarati
  0x0B66, // Odia
  0x0BE6, // Tamil
  0x0C66, // Telugu
  0x0CE6, // Kannada
  0x0D66, // Malayalam
  0x0E50, // Thai
  0x0ED0, // Lao
  0x0F20, // Tibetan
  0x1040, // Burmese
  0x17E0, // Khmer
  0xFF10, // Full width
];

String _toAsciiDigits(String input) => String.fromCharCodes(
  input.runes.map((rune) {
    for (final zero in _zeroDigits) {
      if (rune >= zero && rune <= zero + 9) return 0x30 + rune - zero;
    }
    return rune;
  }),
);
