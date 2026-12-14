import 'dart:convert';

import 'package:assetone/core/network/http_api_client.dart';
import 'package:assetone/core/storage/local_storage.dart';
import 'package:assetone/features/portfolio/data/portfolio_store.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:assetone/features/portfolio/presentation/market_valuation_card.dart';
import 'package:assetone/features/portfolio/presentation/portfolio_form_page.dart';
import 'package:assetone/features/portfolio/presentation/portfolio_inputs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('a listed ETF shows a public chart when the quote API is unset', (
    tester,
  ) async {
    final store = PortfolioStore(MemoryStorage());
    await store.open('test-etf');
    addTearDown(store.dispose);
    final requests = <Uri>[];
    final api = HttpApiClient(
      baseUrl: 'https://assetone.example',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((request) async {
        requests.add(request.url);
        return http.Response(
          '{"code":"market_source_not_configured","message":"Nguồn chưa kết nối"}',
          503,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: PortfolioFormPage(
          store: store,
          kind: AssetKind.etf,
          verificationApi: api,
        ),
      ),
    );

    await tester.tap(find.text('Chọn ETF'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('E1VFVN30 · DCVFM VN30 ETF'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Xem giá và biểu đồ trên FireAnt'));

    final quoteRequest = requests.singleWhere(
      (uri) => uri.path == '/api/market/quote',
    );
    expect(quoteRequest.queryParameters, {'kind': 'etf', 'symbol': 'E1VFVN30'});
    expect(find.text('Giá giao dịch · nghìn đồng/CCQ'), findsOneWidget);
    expect(find.text('Xem giá và biểu đồ trên FireAnt'), findsOneWidget);
    expect(
      tester
          .widget<MarketValuationCard>(find.byType(MarketValuationCard))
          .quote,
      isNull,
    );
    expect(store.positions, isEmpty);
  });

  testWidgets('bond form looks up the exact code and fills the holding value', (
    tester,
  ) async {
    final store = PortfolioStore(MemoryStorage());
    await store.open('test-bond');
    addTearDown(store.dispose);
    final requests = <Uri>[];
    final now = DateTime.now().toUtc();
    final trade = {
      'unitPrice': 100546486,
      'observedAt': now.subtract(const Duration(days: 1)).toIso8601String(),
    };
    final api = HttpApiClient(
      baseUrl: 'https://assetone.example',
      accessTokenProvider: () async => 'test-token',
      client: MockClient((request) async {
        requests.add(request.url);
        final query = request.url.queryParameters;
        final data = {
          'kind': query['kind'],
          'symbol': query['symbol'],
          'currency': 'VND',
          'source': 'HNX · Giá giao dịch cuối ngày (TPDN riêng lẻ)',
          if (request.url.path == '/api/market/quote') ...{
            ...trade,
            'fetchedAt': now.toIso8601String(),
          } else ...{
            'requestedDays': int.parse(query['days']!),
            'coveredDays': 15,
            'points': [trade],
          },
        };
        return http.Response(
          jsonEncode({'data': data}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }),
    );
    addTearDown(api.close);
    await tester.pumpWidget(
      MaterialApp(
        home: PortfolioFormPage(
          store: store,
          kind: AssetKind.bond,
          verificationApi: api,
        ),
      ),
    );

    await tester.enterText(find.byKey(const ValueKey('symbol')), 'vhml12618');
    await tester.pump();
    expect(requests, isEmpty);
    await tester.pump(const Duration(milliseconds: 900));
    await tester.pumpAndSettle();
    final quantity = find.byKey(const ValueKey('quantity'));
    await tester.ensureVisible(quantity);
    await tester.enterText(quantity, '2');
    await tester.pumpAndSettle();

    expect(
      requests.map((uri) => uri.path),
      unorderedEquals(['/api/market/quote', '/api/market/history']),
    );
    expect(
      requests.every((uri) => uri.queryParameters['symbol'] == 'VHML12618'),
      isTrue,
    );
    final card = tester.widget<MarketValuationCard>(
      find.byType(MarketValuationCard),
    );
    expect(card.applied, isTrue);
    expect(card.unit, 'trái phiếu');
    expect(card.quote?.valueFor('2'), 201092972);
    expect(find.text('Ngày giao dịch (Việt Nam)'), findsOneWidget);
    expect(store.positions, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'selecting a fund applies NAV per unit and shows published history',
    (tester) async {
      final store = PortfolioStore(MemoryStorage());
      await store.open('test-open-fund');
      addTearDown(store.dispose);
      final now = DateTime.now().toUtc();
      final nav = {
        'unitPrice': 87594.55,
        'observedAt': now
            .subtract(const Duration(days: 1))
            .toIso8601String()
            .substring(0, 10),
      };
      final requests = <Uri>[];
      final api = HttpApiClient(
        baseUrl: 'https://assetone.example',
        accessTokenProvider: () async => 'test-token',
        client: MockClient((request) async {
          requests.add(request.url);
          return http.Response(
            jsonEncode({
              'data': {
                'kind': 'fund',
                'symbol': 'DCDS',
                'currency': 'VND',
                'source': 'Dragon Capital · NAV/CCQ công bố',
                if (request.url.path == '/api/market/quote') ...{
                  ...nav,
                  'fetchedAt': now.toIso8601String(),
                } else ...{
                  'requestedDays': 30,
                  'coveredDays': 15,
                  'points': [
                    {
                      'unitPrice': 87542.25,
                      'observedAt': now
                          .subtract(const Duration(days: 2))
                          .toIso8601String(),
                    },
                    nav,
                  ],
                },
              },
            }),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
        }),
      );
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: PortfolioFormPage(
            store: store,
            kind: AssetKind.fund,
            verificationApi: api,
          ),
        ),
      );
      await tester.tap(find.text('Chọn Quỹ đầu tư'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('DCDS · Quỹ đầu tư chứng khoán năng động DC'));
      await tester.pumpAndSettle();

      final card = tester.widget<MarketValuationCard>(
        find.byType(MarketValuationCard),
      );
      expect(card.applied, isTrue);
      expect(card.unit, 'CCQ');
      expect(card.quote?.valueFor('2'), 175189);
      expect(find.text('Ngày định giá (Việt Nam)'), findsOneWidget);
      expect(find.text('Biểu đồ NAV/CCQ'), findsOneWidget);
      expect(find.textContaining('Điểm giá gần nhất'), findsOneWidget);
      expect(find.text('87.594,55 ₫'), findsWidgets);
      expect(
        requests.map((uri) => uri.path),
        unorderedEquals(['/api/market/quote', '/api/market/history']),
      );
      expect(
        requests.every((uri) => uri.queryParameters['symbol'] == 'DCDS'),
        isTrue,
      );
      expect(store.positions, isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

  for (final kind in AssetKind.values) {
    testWidgets(
      '${kind.name}: distinct asset, valuation and summary sections',
      (tester) async {
        final store = PortfolioStore(MemoryStorage());
        await store.open('test-user');
        addTearDown(store.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: PortfolioFormPage(store: store, kind: kind),
          ),
        );
        final sections = tester
            .widgetList<PortfolioSection>(
              find.byType(PortfolioSection, skipOffstage: false),
            )
            .map((s) => s.title)
            .toList();
        expect(sections, contains('Thông tin ${kind.label}'));
        expect(sections, contains('Tổng hợp trước khi lưu'));
        expect(sections, contains('Thị trường & biểu đồ'));
        expect(sections, contains('Ghi chú và chứng từ'));
        if (kind.isQuantityBased) {
          expect(sections, contains('Số lượng đang nắm giữ'));
        }
        if (kind == AssetKind.debt) {
          expect(sections, contains('Dư nợ hiện tại'));
        }
        if (kind == AssetKind.deposit) {
          expect(sections, contains('Giá trị tiền gửi'));
        }
        if (kind == AssetKind.crypto) {
          expect(sections, contains('Giao dịch ghi nhận và giá vốn'));
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
