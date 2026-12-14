import 'package:flutter_test/flutter_test.dart';
import 'package:assetone/core/storage/local_storage.dart';
import 'package:assetone/features/portfolio/domain/market_quote.dart';
import 'package:assetone/features/portfolio/domain/investment_report.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:assetone/features/portfolio/data/portfolio_store.dart';

Map<String, Object> response({
  String symbol = 'FPT',
  String? observedAt,
  num price = 125000,
}) => {
  'kind': 'stock',
  'symbol': symbol,
  'currency': 'VND',
  'source': 'Test fixture',
  'unitPrice': price,
  'observedAt': observedAt ?? DateTime.now().toUtc().toIso8601String(),
  'fetchedAt': DateTime.now().toUtc().toIso8601String(),
};
void main() {
  test('gold symbols map only supported product and unit', () {
    expect(goldMarketSymbol('Vàng SJC', 'SJC', 'Chỉ'), 'SJC-CHI');
    expect(goldMarketSymbol('Vàng nhẫn 9999', 'SJC', 'Gram'), 'SJCRING-GRAM');
    expect(goldMarketSymbol('Vàng nhẫn 9999', 'DOJI', 'Chỉ'), '');
    expect(supportsMarketQuote(AssetKind.metal, 'SJC-CHI'), isTrue);
    expect(supportsMarketQuote(AssetKind.fund, 'VCBF-BCF'), isTrue);
    expect(supportsMarketQuote(AssetKind.bond, 'ABC1234567'), isTrue);
  });

  test(
    'aggregate only counts holdings with explicit valuation and usable cost',
    () async {
      final store = PortfolioStore(MemoryStorage());
      addTearDown(store.dispose);
      await store.open('partial-report');
      await store.createPosition(
        kind: AssetKind.vehicle,
        name: 'Car',
        cost: 100000000,
        marketValue: 85000000,
        details: {'valuationMode': 'manual'},
      );
      await store.createPosition(
        kind: AssetKind.stock,
        name: 'Unpriced stock with fees',
        symbol: 'FPT',
        quantity: '20',
        cost: 600100,
        marketValue: 600000,
        details: {'valuationMode': 'pending'},
      );
      await store.createPosition(
        kind: AssetKind.other,
        name: 'Known zero return',
        cost: 500000,
        marketValue: 500000,
        details: {'valuationMode': 'manual'},
      );
      final report = InvestmentReport.read(store.positions, store.activity);
      expect(report.unknownPositions, 1);
      expect(report.unrealized, BigInt.from(-15000000));
      expect(report.returnBasisPoints, isNull);
      expect(
        InvestmentReport.holdingProfitLabel(store.positions[0]),
        '-15.000.000 ₫ (-15,00%)',
      );
      expect(
        InvestmentReport.holdingProfitLabel(store.positions[1]),
        'Chờ định giá',
      );
      expect(
        InvestmentReport.holdingProfitLabel(store.positions[2]),
        '0 ₫ (0,00%)',
      );
    },
  );
  test(
    'quote rejects wrong ticker or stale price and multiplies exact quantities',
    () {
      final q = MarketQuote.fromJson(response(), AssetKind.stock, 'FPT');
      expect(q.valueFor('100'), 12500000);
      expect(
        () => MarketQuote.fromJson(
          response(symbol: 'HPG'),
          AssetKind.stock,
          'FPT',
        ),
        throwsFormatException,
      );
      expect(
        () => MarketQuote.fromJson(
          response(observedAt: '2000-01-01'),
          AssetKind.stock,
          'FPT',
        ),
        throwsFormatException,
      );
    },
  );
  test(
    'quote updates market value, history and profit but not cost, holdings or cash',
    () async {
      final store = PortfolioStore(MemoryStorage());
      addTearDown(store.dispose);
      await store.open('test-user');
      await store.createPosition(
        kind: AssetKind.stock,
        name: 'FPT',
        symbol: 'FPT',
        quantity: '100',
        cost: 10000000,
        marketValue: 10000000,
      );
      final old = store.positions.single;
      final quote = MarketQuote.fromJson(response(), AssetKind.stock, 'FPT');
      final cash = store.totals.cash;
      final activities = store.activity.length;
      await store.applyMarketQuote(expected: old, quote: quote);
      final next = store.positions.single;
      expect(next.marketValue, 12500000);
      expect(next.cost, old.cost);
      expect(next.quantity, old.quantity);
      expect(next.profit, 2500000);
      expect(store.totals.cash, cash);
      expect(store.totals.netWorth, 12500000);
      expect(store.history.last.netWorth, 12500000);
      expect(store.activity.length, activities);
      expect(next.details['valuationSource'], 'Test fixture');
      await expectLater(
        store.applyMarketQuote(expected: old, quote: quote),
        throwsA(isA<PortfolioException>()),
      );
      await store.revalue(positionId: next.id, marketValue: 11000000);
      expect(store.positions.single.details['valuationMode'], 'manual');
      expect(store.positions.single.details['quoteObservedAt'], isNull);
      await expectLater(
        store.applyMarketQuote(expected: store.positions.single, quote: quote),
        throwsA(isA<PortfolioException>()),
      );
      await store.applyMarketQuote(
        expected: store.positions.single,
        quote: quote,
        enableMarket: true,
      );
      expect(store.positions.single.marketValue, 12500000);
    },
  );
}
