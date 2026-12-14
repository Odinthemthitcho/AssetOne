import 'portfolio_models.dart';

/// Cumulative performance using the cost basis recorded for holdings and exits.
final class InvestmentReport {
  const InvestmentReport._({
    required this.realized,
    required this.unrealized,
    required this.basis,
    required this.unknownExits,
    required this.unknownPositions,
  });

  factory InvestmentReport.read(
    Iterable<Position> positions,
    Iterable<LedgerEntry> entries,
  ) {
    var realized = BigInt.zero;
    var basis = BigInt.zero;
    BigInt? unrealized;
    var unknownPositions = 0;
    for (final position in positions.where(
      (position) => position.tracksHoldingProfit,
    )) {
      final profit = position.profit;
      if (profit == null) {
        unknownPositions++;
        continue;
      }
      unrealized = (unrealized ?? BigInt.zero) + BigInt.from(profit);
      basis += BigInt.from(position.cost);
    }
    var unknownExits = 0;
    for (final entry in entries) {
      if (entry.type != EntryKind.sale && entry.type != EntryKind.redemption) {
        continue;
      }
      final profit = entry.realizedProfit;
      if (profit == null || profit > entry.amount) {
        unknownExits++;
        continue;
      }
      realized += BigInt.from(profit);
      basis += BigInt.from(entry.amount) - BigInt.from(profit);
    }
    return InvestmentReport._(
      realized: realized,
      unrealized: unrealized,
      basis: basis,
      unknownExits: unknownExits,
      unknownPositions: unknownPositions,
    );
  }

  final BigInt realized;
  final BigInt? unrealized;
  final BigInt basis;
  final int unknownExits;
  final int unknownPositions;

  /// Percent with two decimal places, rounded half away from zero.
  BigInt? get returnBasisPoints =>
      unknownExits == 0 && unknownPositions == 0 && basis > BigInt.zero
      ? percentageBasisPoints(realized + (unrealized ?? BigInt.zero), basis)
      : null;

  /// Format the current holding result and its return on recorded cost.
  static String holdingProfitLabel(Position position) {
    final profit = position.profit;
    if (profit == null) {
      return position.hasValuation ? 'Thiếu giá vốn' : 'Chờ định giá';
    }
    final amount = BigInt.from(profit);
    final rate = percentageBasisPoints(amount, BigInt.from(position.cost));
    final amountSign = profit > 0 ? '+' : '';
    final rateSign = rate > BigInt.zero ? '+' : '';
    return '$amountSign${formatVnd(amount)} ($rateSign${formatPercentage(rate)})';
  }

  static BigInt percentageBasisPoints(BigInt amount, BigInt total) {
    final rounded =
        (amount.abs() * BigInt.from(10000) + total ~/ BigInt.two) ~/ total;
    return amount.isNegative ? -rounded : rounded;
  }

  static String formatVnd(BigInt value) {
    final amount = value.abs().toString().replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return '${value.isNegative ? '-' : ''}$amount ₫';
  }

  static String formatPercentage(BigInt basisPoints) {
    final magnitude = basisPoints.abs().toString().padLeft(3, '0');
    return '${basisPoints.isNegative ? '-' : ''}${magnitude.substring(0, magnitude.length - 2)},'
        '${magnitude.substring(magnitude.length - 2)}%';
  }
}
