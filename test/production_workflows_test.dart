import 'dart:async';
import 'dart:convert';

import 'package:assetone/core/network/api_client.dart';
import 'package:assetone/core/network/http_api_client.dart';
import 'package:assetone/core/storage/local_storage.dart';
import 'package:assetone/core/storage/secure_token_storage.dart';
import 'package:assetone/core/theme/app_theme.dart';
import 'package:assetone/features/auth/data/api_auth.dart';
import 'package:assetone/features/portfolio/data/portfolio_store.dart';
import 'package:assetone/features/portfolio/domain/investment_report.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:assetone/features/portfolio/domain/reference_valuation.dart';
import 'package:assetone/features/portfolio/presentation/live_stock_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'collection moves cash without increasing net worth and savings remembers month',
    () async {
      final store = PortfolioStore(MemoryStorage());
      addTearDown(store.dispose);
      await store.open('receivable');
      await store.createAccount(name: 'Cash');
      await store.createPosition(
        kind: AssetKind.other,
        name: 'Repayment',
        cost: 1000,
        marketValue: 1000,
        details: {'category': receivableCategory},
      );
      final id = store.positions.single.id;
      final account = store.accounts.single.id;
      await store.collectReceivable(
        positionId: id,
        principal: 700,
        accountId: account,
      );
      expect(store.totals.netWorth, 1000);
      expect(store.totals.cash, 700);
      expect(store.positions.single.marketValue, 300);
      await expectLater(
        store.collectReceivable(
          positionId: id,
          principal: 400,
          accountId: account,
        ),
        throwsA(isA<PortfolioException>()),
      );
      await store.collectReceivable(
        positionId: id,
        principal: 300,
        accountId: account,
      );
      expect(store.positions.single.closed, true);
      expect(store.totals.netWorth, 1000);
      final now = DateTime.now();
      await store.setSavingsGoal(now, 500);
      await store.open('receivable');
      expect(store.planFor(now).savingsGoal, 500);
      expect(store.planFor(now).savingsRecorded, 0);
      expect(store.backupDocument()['savingsGoals'], isNotEmpty);
    },
  );

  test(
    'cost basis, proceeds, ROI, net worth and VND conversion stay exact',
    () async {
      final store = PortfolioStore(MemoryStorage());
      addTearDown(store.dispose);
      await store.open('portfolio');
      await store.createAccount(name: 'Cash', openingBalance: 100000);
      final wallet = store.accounts.single.id;
      await store.createPosition(
        kind: AssetKind.stock,
        name: 'SSI',
        quantity: '2',
        cost: 21000,
        marketValue: 20000,
        accountId: wallet,
        debitAccount: true,
      );
      final asset = store.positions.single;
      await store.trade(
        positionId: asset.id,
        buy: false,
        quantity: '1',
        unitPrice: '13000',
        fee: 100,
        accountId: wallet,
      );
      await store.createPosition(
        kind: AssetKind.debt,
        name: 'Loan',
        cost: 10000,
        marketValue: 10000,
      );
      final totals = store.totals;
      final report = InvestmentReport.read(store.positions, store.activity);
      expect(totals.assets, 104900);
      expect(totals.debts, 10000);
      expect(totals.netWorth, 94900);
      expect(totals.investedCost, 10500);
      expect(report.realized, BigInt.from(2400));
      expect(report.unrealized, BigInt.from(2500));
      expect(report.returnBasisPoints, BigInt.from(2333));
      expect(PortfolioAmounts.product('3.25', '19.81', '25450'), 1638535);
      expect(
        InvestmentReport.percentageBasisPoints(BigInt.one, BigInt.from(3)),
        BigInt.from(3333),
      );
    },
  );

  test(
    'reference valuation applies once to ownership and persists provenance',
    () async {
      final store = PortfolioStore(MemoryStorage());
      addTearDown(store.dispose);
      await store.open('owner-a');
      await store.createPosition(
        kind: AssetKind.realEstate,
        name: 'Land',
        cost: 1600000000,
        marketValue: 1800000000,
        details: {'ownershipPercent': '25'},
      );
      final original = store.positions.single;
      final at = DateTime.now().toUtc().toIso8601String();
      final reference = ReferenceValuation.fromData({
        'kind': 'realEstate',
        'currency': 'VND',
        'basis': 'asking_price_comparables',
        'source': 'Reference provider',
        'sourceUrl': 'https://example.invalid/source',
        'fetchedAt': at,
        'identity': {'district': 'Test', 'ward': 'Test', 'areaM2': '100'},
        'low': '1600000000',
        'high': '2400000000',
        'estimate': '2000000000',
        'sampleCount': 3,
        'samples': [
          for (var i = 0; i < 3; i++)
            {
              'url': 'https://example.invalid/$i',
              'observedAt': at,
              'price': '2000000000',
              'areaM2': '100',
            },
        ],
      }, AssetKind.realEstate);
      await store.applyReferenceValuation(original, reference);
      expect(store.positions.single.marketValue, 500000000);
      expect(store.positions.single.cost, 400000000);
      expect(
        store.positions.single.details['referenceSource'],
        'Reference provider',
      );
      expect(store.activity.first.type, EntryKind.valuation);
      await expectLater(
        store.applyReferenceValuation(original, reference),
        throwsA(isA<PortfolioException>()),
      );
      await store.revalue(positionId: original.id, marketValue: 520000000);
      expect(store.positions.single.details['referenceSource'], isNull);
      await store.open('owner-b');
      await store.createAccount(name: 'Distinct owner');
      await store.eraseProfile('owner-a');
      expect(store.accounts.single.name, 'Distinct owner');
      await store.open('owner-a');
      expect(store.positions, isEmpty);
    },
  );

  test(
    'remembered session coalesces refresh and logout uses the rotated credential',
    () async {
      FlutterSecureStorage.setMockInitialValues({});
      final storage = MemoryStorage();
      final secure = SecureTokenStorage();
      var now = DateTime.utc(2026, 12, 11);
      var refreshed = 0;
      String? revoked;
      final first = List.filled(64, 'a').join();
      final next = List.filled(64, 'b').join();
      Map<String, Object?> session(String refresh) {
        final claims = base64Url.encode(
          utf8.encode(
            jsonEncode({
              'sub': 'account',
              'sid': 'session',
              'email': 'test@example.invalid',
              'exp':
                  now.add(const Duration(minutes: 2)).millisecondsSinceEpoch ~/
                  1000,
            }),
          ),
        );
        return {
          'data': {
            'user': {
              'userId': 'account',
              'fullName': 'Test User',
              'email': 'test@example.invalid',
            },
            'accessToken': 'test.$claims.signature',
            'refreshToken': refresh,
            'refreshExpiresAt': now
                .add(const Duration(days: 1))
                .toIso8601String(),
          },
        };
      }

      final api = HttpApiClient(
        baseUrl: 'https://example.invalid',
        client: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          Map<String, Object?>? response;
          switch (request.url.path) {
            case '/api/auth/login':
              response = session(first);
            case '/api/auth/refresh':
              refreshed++;
              expect(body['refreshToken'], first);
              response = session(next);
            case '/api/auth/logout':
              revoked = body['refreshToken'] as String?;
          }
          return http.Response(
            response == null ? '' : jsonEncode(response),
            response == null ? 204 : 200,
          );
        }),
      );
      addTearDown(api.close);
      final auth = ApiAuth(
        apiClient: api,
        tokenStorage: secure,
        profileStorage: storage,
        now: () => now,
      );
      await auth.signIn(
        'test@example.invalid',
        'test-password',
        remember: true,
      );
      now = now.add(const Duration(minutes: 3));
      final tokens = await Future.wait([
        auth.getAccessToken(),
        auth.getAccessToken(),
      ]);
      expect(tokens.first, tokens.last);
      expect(refreshed, 1);
      final restored = ApiAuth(
        apiClient: api,
        tokenStorage: secure,
        profileStorage: storage,
        now: () => now,
      );
      expect((await restored.restore())?.id, 'account');
      expect(await auth.signOut(), true);
      expect(revoked, next);
      expect(await restored.restore(), isNull);
    },
  );

  for (final theme in [AppTheme.light, AppTheme.dark]) {
    testWidgets(
      'live stock card fits narrow layout with ${theme.brightness.name} theme',
      (tester) async {
        tester.view.physicalSize = const Size(320, 740);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final events = _LiveEvents();
        addTearDown(events.stream.close);
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
              child: Scaffold(
                body: ListView(
                  children: [LiveStockCard(api: events, symbol: 'SSI')],
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Xem giá trực tiếp'));
        events.stream.add({
          'state': 'connected',
          'tick': {
            'observedAt': '2026-12-11T02:30:00Z',
            'price': '45500',
            'currency': 'VND',
            'symbol': 'SSI',
          },
        });
        await tester.pump();
        expect(find.text('45.500 ₫'), findsOneWidget);
        expect(find.textContaining('09:30:00'), findsOneWidget);
        await tester.tap(find.text('Dừng nhận giá'));
        await tester.pump();
        expect(find.text('Đã dừng nhận giá'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
}

class _LiveEvents implements EventStreamApiClient {
  final stream = StreamController<Map<String, Object?>>();

  @override
  Stream<Map<String, Object?>> getEvents(
    String path, {
    required Map<String, String> query,
  }) {
    expect(path, '/api/market/live');
    expect(query, {'symbol': 'SSI'});
    return stream.stream;
  }
}
