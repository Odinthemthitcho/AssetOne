import 'portfolio_amounts.dart';

/// A matched trade from SSI, with a timestamp supplied by the exchange feed.
final class LiveStockTick {
  const LiveStockTick(this.price, this.observedAt);

  final int price;
  final DateTime observedAt;

  static LiveStockTick? read(Object? input, String symbol) {
    if (input is! Map ||
        input['symbol'] != symbol ||
        input['currency'] != 'VND') {
      return null;
    }
    final priceText = input['price'];
    final timeText = input['observedAt'];
    final price = priceText is String ? int.tryParse(priceText) : null;
    final time = timeText is String ? DateTime.tryParse(timeText) : null;
    if (price == null ||
        price <= 0 ||
        price > PortfolioAmounts.maxVnd ||
        time == null) {
      return null;
    }
    return LiveStockTick(price, time);
  }
}
