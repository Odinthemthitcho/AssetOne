import 'package:assetone/core/storage/local_storage.dart';
import 'package:assetone/features/portfolio/data/portfolio_store.dart';
import 'package:assetone/features/portfolio/domain/market_history.dart';
import 'package:assetone/features/portfolio/domain/market_quote.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:assetone/features/portfolio/presentation/market_history_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'quote snapshots survive reopening and never change holdings or ledger',
    () async {
      final storage = MemoryStorage();
      final store = PortfolioStore(storage);
      addTearDown(store.dispose);
      await store.open('history-test');
      final now = DateTime.now();
      final quote = MarketQuote.fromJson(
        {
          'kind': 'stock',
          'symbol': 'FPT',
          'currency': 'VND',
          'source': 'Fixture',
          'unitPrice': 125000,
          'observedAt': now.toIso8601String(),
          'fetchedAt': now.toIso8601String(),
        },
        AssetKind.stock,
        'FPT',
      );
      await store.recordMarketObservation(quote);
      await store.recordMarketObservation(quote);
      expect(store.positions, isEmpty);
      expect(store.activity, isEmpty);
      store.close();
      await store.open('history-test');
      expect(
        store.marketObservations(AssetKind.stock, 'FPT').single.price,
        125000,
      );
      expect(store.marketObservations(AssetKind.stock, 'HPG'), isEmpty);
      await store.open('another-profile');
      expect(store.marketObservations(AssetKind.stock, 'FPT'), isEmpty);
    },
  );
  test(
    'purchase points include exact initial purchase and subsequent buys only',
    () async {
      final store = PortfolioStore(MemoryStorage());
      addTearDown(store.dispose);
      await store.open('purchase-test');
      await store.createPosition(
        kind: AssetKind.stock,
        name: 'FPT',
        symbol: 'FPT',
        quantity: '10',
        cost: 1000010,
        marketValue: 1000000,
        operationLabel: 'Mua',
        initialUnitPriceVnd: '100000',
        initialFee: 10,
      );
      final id = store.positions.single.id;
      await store.trade(
        positionId: id,
        buy: true,
        quantity: '2',
        unitPrice: '110000',
        fee: 20,
      );
      await store.trade(
        positionId: id,
        buy: false,
        quantity: '1',
        unitPrice: '120000',
      );
      final points = purchasesFor(
        store.positions,
        store.activity,
        AssetKind.stock,
        'FPT',
      );
      expect(points.length, 2);
      expect(points.map((p) => p.price), unorderedEquals([100000, 110000]));
      expect(
        purchasesFor(store.positions, store.activity, AssetKind.stock, 'HPG'),
        isEmpty,
      );
    },
  );
  testWidgets(
    'empty market remains honest and a real observation is displayed',
    (tester) async {
      final now = DateTime.now();
      Future<void> show(List<MarketObservation> local) async =>
          tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(
                  child: MarketHistoryCard(
                    kind: AssetKind.stock,
                    symbol: 'FPT',
                    unit: 'CP',
                    supported: true,
                    local: local,
                    purchases: const [],
                  ),
                ),
              ),
            ),
          );
      await show([]);
      expect(find.text('Chưa có lịch sử giá'), findsOneWidget);
      await show([MarketObservation(now, 125000, 'Fixture')]);
      expect(find.text('125.000 ₫'), findsOneWidget);
      expect(
        find.text('Mới có 1 điểm giá thật; cần ít nhất 2 điểm để vẽ đường.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
}
