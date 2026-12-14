import 'market_quote.dart';
import 'portfolio_models.dart';

/// A real provider observation, not an estimated historical price.
final class MarketObservation {
  const MarketObservation(this.date, this.price, this.source);
  final DateTime date;
  final double price;
  final String source;

  factory MarketObservation.quote(MarketQuote quote) => MarketObservation(
    quote.observedAt,
    double.parse(quote.unitPrice),
    quote.source,
  );
  static MarketObservation? read(Map data, String source) {
    final date = DateTime.tryParse(data['observedAt']?.toString() ?? '');
    final price = double.tryParse(data['unitPrice']?.toString() ?? '');
    if (date == null ||
        price == null ||
        !price.isFinite ||
        price <= 0 ||
        price > PortfolioAmounts.maxVnd ||
        source.trim().isEmpty ||
        date.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      return null;
    }
    return MarketObservation(date, price, source);
  }

  Map<String, dynamic> toJson() => {
    'observedAt': date.toIso8601String(),
    'unitPrice': price,
    'source': source,
  };
}

final class PurchasePoint {
  const PurchasePoint({
    required this.date,
    required this.quantity,
    required this.price,
    required this.total,
    required this.fee,
    this.draft = false,
  });
  final DateTime date;
  final String quantity;
  final double price;
  final int total;
  final int fee;
  final bool draft;
}

/// Only explicit purchase entries with a recorded unit price are charted.
List<PurchasePoint> purchasesFor(
  List<Position> positions,
  List<LedgerEntry> entries,
  AssetKind kind,
  String symbol,
) {
  if (!kind.isQuantityBased || symbol.isEmpty) return [];
  final ids = positions
      .where((p) => p.kind == kind && marketSymbolForPosition(p) == symbol)
      .map((p) => p.id)
      .toSet();
  final points = <PurchasePoint>[];
  for (final e in entries) {
    if (!ids.contains(e.positionId) ||
        !(e.type == EntryKind.purchase ||
            (e.type == EntryKind.acquisition &&
                e.title.startsWith('Mua · ')))) {
      continue;
    }
    final price = double.tryParse(e.unitPrice ?? '');
    final qty = double.tryParse(e.quantity ?? '');
    if (price == null ||
        qty == null ||
        !price.isFinite ||
        !qty.isFinite ||
        price <= 0 ||
        qty <= 0) {
      continue;
    }
    points.add(
      PurchasePoint(
        date: e.date,
        quantity: e.quantity!,
        price: price,
        total: e.amount,
        fee: e.fee,
      ),
    );
  }
  return points..sort((a, b) => a.date.compareTo(b.date));
}

List<MarketObservation> observationsInRange(
  Iterable<MarketObservation> values,
  int days,
  DateTime now,
) {
  final unique = <int, MarketObservation>{};
  for (final p in values) {
    if (p.date.isBefore(now.subtract(Duration(days: days))) ||
        p.date.isAfter(now.add(const Duration(minutes: 5))) ||
        !p.price.isFinite ||
        p.price <= 0) {
      continue;
    }
    unique[p.date.millisecondsSinceEpoch] = p;
  }
  return unique.values.toList()..sort((a, b) => a.date.compareTo(b.date));
}
