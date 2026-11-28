/// Integer-centavos money formatting helpers.
/// All monetary math stays in `int` centavos; division by 100 happens only here.
abstract final class CentavosFormatter {
  /// Formats centavos as Bolivianos:
  /// - `18800` -> `"Bs 188"`
  /// - `2550` -> `"Bs 25.50"`
  /// - `240000` -> `"Bs 2,400"`
  static String formatBs(int centavos) {
    final isNegative = centavos < 0;
    final absVal = centavos.abs();
    final whole = absVal ~/ 100;
    final rem = absVal % 100;

    final wholeFormatted = _withThousandsSeparator(whole);
    final sign = isNegative ? '-' : '';
    if (rem == 0) {
      return '${sign}Bs $wholeFormatted';
    }
    final decimals = rem.toString().padLeft(2, '0');
    return '${sign}Bs $wholeFormatted.$decimals';
  }

  /// Formats basis points (`0..10000`) into clean percentage string.
  /// Matches spec: `(bp / 100.0).toStringAsFixed(bp % 100 == 0 ? 0 : 1)`
  static String formatPercentFromBp(int bp) {
    final clamped = bp.clamp(0, 10000);
    final decimals = clamped % 100 == 0 ? 0 : 1;
    return '${(clamped / 100.0).toStringAsFixed(decimals)}%';
  }

  /// Formats micro-USD (`1_000_000` = USD 1.00) for X-Ray compute cost display.
  static String formatUsdMicros(int micros) {
    final usd = micros / 1000000.0;
    return 'USD ${usd.toStringAsFixed(4)}';
  }

  /// Formats micro-USD converted to approximate Bolivianos for X-Ray display.
  static String formatBobFromUsdMicros(int micros, {double rate = 6.96}) {
    final bob = (micros / 1000000.0) * rate;
    return 'Bs ${bob.toStringAsFixed(3)}';
  }

  static String _withThousandsSeparator(int value) {
    final digits = value.toString();
    if (digits.length <= 3) return digits;
    final buf = StringBuffer();
    final firstGroup = digits.length % 3;
    if (firstGroup > 0) {
      buf.write(digits.substring(0, firstGroup));
      if (digits.length > firstGroup) buf.write(',');
    }
    for (var i = firstGroup; i < digits.length; i += 3) {
      if (i > firstGroup) buf.write(',');
      buf.write(digits.substring(i, i + 3));
    }
    return buf.toString();
  }
}
