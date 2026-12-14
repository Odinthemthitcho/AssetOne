import 'package:assetone/core/network/api_client.dart';
import 'package:assetone/core/storage/local_storage.dart';
import 'package:assetone/features/overview/auxiliary_pages.dart';
import 'package:assetone/features/portfolio/data/portfolio_store.dart';
import 'package:assetone/features/portfolio/domain/market_quote.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:assetone/features/portfolio/presentation/market_history_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _HistoryApi implements ApiClient {
  final calls = <Map<String, String>>[];
  @override
  Future<Map<String, Object?>> get(
    String path, {
    Map<String, String>? query,
    bool authenticated = true,
  }) async {
    expect(path, '/api/market/history');
    expect(authenticated, isTrue);
    calls.add(Map.of(query!));
    final q = calls.last;
    final now = DateTime.now();
    return {
      'data': {
        'kind': q['kind'],
        'symbol': q['symbol'],
        'currency': 'VND',
        'requestedDays': int.parse(q['days']!),
        'coveredDays': 7,
        'source': 'Test provider',
        'points': [
          {
            'observedAt': now
                .subtract(const Duration(days: 2))
                .toIso8601String(),
            'unitPrice': 120000,
          },
          {
            'observedAt': now
                .subtract(const Duration(days: 1))
                .toIso8601String(),
            'unitPrice': 125000,
          },
        ],
      },
    };
  }

  @override
  Future<Map<String, Object?>> post(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) => throw UnimplementedError();
  @override
  Future<Map<String, Object?>> patch(
    String path, {
    Map<String, Object?>? body,
    bool authenticated = true,
  }) => throw UnimplementedError();
  @override
  Future<Map<String, Object?>> delete(
    String path, {
    bool authenticated = true,
  }) => throw UnimplementedError();
}

void main() {
  testWidgets('holding profit appears only after a usable valuation', (
    tester,
  ) async {
    final store = PortfolioStore(MemoryStorage());
    await store.open('profit-tab-test');
    addTearDown(store.dispose);
    await store.createPosition(
      kind: AssetKind.stock,
      name: 'CTCP FPT',
      symbol: 'FPT',
      quantity: '20',
      cost: 600000,
      marketValue: 600000,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: AssetOneMarketPage(store: store)),
      ),
    );
    final pending = find.text('Lãi/lỗ chưa thực hiện');
    await tester.ensureVisible(pending);
    expect(find.text('Chờ định giá'), findsWidgets);
    expect(find.text('+0 ₫'), findsNothing);

    final now = DateTime.now().toUtc();
    final quote = MarketQuote.fromJson(
      {
        'kind': 'stock',
        'symbol': 'FPT',
        'currency': 'VND',
        'unitPrice': 48300,
        'source': 'CafeF · Giá đóng cửa chưa điều chỉnh',
        'observedAt': now
            .subtract(const Duration(days: 1))
            .toIso8601String()
            .substring(0, 10),
        'fetchedAt': now.toIso8601String(),
      },
      AssetKind.stock,
      'FPT',
    );
    await store.applyMarketQuote(
      expected: store.positions.single,
      quote: quote,
    );
    await tester.pumpAndSettle();
    expect(find.text('966.000 ₫'), findsOneWidget);
    expect(find.text('+366.000 ₫ (+61,00%)'), findsOneWidget);
    expect(store.positions.single.cost, 600000);
    expect(store.positions.single.quantity, '20');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'main Market tab calls authenticated history and displays actual saved purchase points',
    (tester) async {
      final store = PortfolioStore(MemoryStorage());
      await store.open('tab-test');
      addTearDown(store.dispose);
      await store.createPosition(
        kind: AssetKind.stock,
        name: 'FPT',
        symbol: 'FPT',
        quantity: '10',
        cost: 1000000,
        marketValue: 1250000,
        operationLabel: 'Mua',
        initialUnitPriceVnd: '100000',
      );
      final api = _HistoryApi();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AssetOneMarketPage(store: store, api: api),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Thị trường & biểu đồ tài sản'), findsOneWidget);
      expect(find.byType(MarketHistoryCard), findsOneWidget);
      expect(api.calls.single['symbol'], 'FPT');
      final card = tester.widget<MarketHistoryCard>(
        find.byType(MarketHistoryCard),
      );
      expect(card.purchases.single.price, 100000);
      expect(card.averageCost, 100000);
      expect(find.text('125.000 ₫'), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'non-market asset remains visible and uses only recorded valuations',
    (tester) async {
      final store = PortfolioStore(MemoryStorage());
      await store.open('manual-tab');
      addTearDown(store.dispose);
      await store.createPosition(
        kind: AssetKind.vehicle,
        name: 'Xe',
        cost: 100000000,
        marketValue: 90000000,
      );
      await store.revalue(
        positionId: store.positions.single.id,
        marketValue: 85000000,
      );
      final api = _HistoryApi();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AssetOneMarketPage(store: store, api: api),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final card = tester.widget<MarketHistoryCard>(
        find.byType(MarketHistoryCard),
      );
      expect(card.supported, isFalse);
      expect(card.recorded.single.price, 85000000);
      expect(api.calls, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
