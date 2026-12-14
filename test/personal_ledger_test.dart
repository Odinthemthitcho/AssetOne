import 'dart:convert';
import 'package:assetone/features/portfolio/domain/activity_csv.dart';
import 'package:assetone/core/storage/local_storage.dart';
import 'package:assetone/features/portfolio/data/portfolio_store.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:assetone/features/assets/data/models/asset_summary_model.dart';
import 'package:assetone/core/network/http_api_client.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late PortfolioStore s;
  final today = DateTime.now();
  setUp(() async {
    s = PortfolioStore(MemoryStorage());
    await s.open('a');
    await s.createAccount(name: 'Ví', openingBalance: 1000000);
  });
  tearDown(() => s.dispose());
  test(
    'Monthly expenses exclude transfers, investments and cash adjustments',
    () async {
      await s.setBudget(today, 150000);
      final a = s.accounts.single.id;
      await s.createAccount(name: 'NH');
      await s.transfer(fromId: a, toId: s.accounts.last.id, amount: 20000);
      await s.createPosition(
        kind: AssetKind.stock,
        name: 'FPT',
        cost: 100000,
        marketValue: 120000,
        accountId: a,
        debitAccount: true,
      );
      await s.addCash(accountId: a, amount: 30000, deposit: false);
      await s.recordPersonal(
        accountId: a,
        income: true,
        category: 'Lương',
        amount: 2000000,
      );
      await s.recordPersonal(
        accountId: a,
        income: false,
        category: 'Nhà ở',
        amount: 200000,
      );
      final p = s.planFor(today);
      expect(p.remaining, -50000);
      expect(p.progress, 1);
      expect(p.net, 1800000);
      expect(p.ranked.single.key, 'Nhà ở');
      expect(s.totals.netWorth, 2790000);
      expect(s.planFor(DateTime(today.year, today.month - 1)).spent, 0);
      await s.open('b');
      expect(s.planFor(today).limit, 0);
      expect(s.activity, isEmpty);
      await s.open('a');
      expect(s.planFor(today).limit, 150000);
      expect(s.planFor(today).spent, 200000);
    },
  );
  test('No overdraft for concurrent or backdated expenses', () async {
    Future<void> spend([DateTime? date]) => s.recordPersonal(
      accountId: s.accounts.first.id,
      income: false,
      category: 'Đi lại',
      amount: 650000,
      date: date,
    );
    await expectLater(
      spend(today.subtract(const Duration(days: 1))),
      throwsA(isA<PortfolioException>()),
    );
    final first = spend();
    final second = spend();
    await first;
    await expectLater(second, throwsA(isA<PortfolioException>()));
    expect(s.totals.cash, 350000);
    expect(s.activity.length, 2);
  });
  test('Invalid amounts and categories leave state unchanged', () async {
    await expectLater(
      s.setBudget(today, -1),
      throwsA(isA<PortfolioException>()),
    );
    await expectLater(
      s.recordPersonal(
        accountId: s.accounts.first.id,
        income: false,
        category: 'Lương',
        amount: 1,
      ),
      throwsA(isA<PortfolioException>()),
    );
    expect(s.totals.cash, 1000000);
  });
  test('Older ledgers without budget or categories remain readable', () async {
    final old = s.backupDocument()
      ..remove('budgets')
      ..remove('autoMarket');
    old['entries'][0].remove('category');
    await s.restoreDocument(old, expected: s.revisionToken);
    expect(s.planFor(today).limit, 0);
    expect(s.autoMarket, true);
    expect(s.totals.cash, 1000000);
  });
  test('Restore, rollback and hidden state protect the local book', () async {
    await s.createPosition(
      kind: AssetKind.other,
      name: 'Tủ',
      cost: 30,
      marketValue: 20,
      details: {
        'attachmentUri': 'content://only-local',
        'attachmentReference': 'file.pdf',
      },
    );
    final doc = s.backupDocument();
    expect(jsonEncode(doc), isNot(contains('content://')));
    await s.setBalanceHidden(true);
    await s.setBudget(today, 123);
    await s.restoreDocument(doc, expected: s.revisionToken);
    expect(s.balanceHidden, true);
    expect(s.planFor(today).limit, 0);
    await s.restoreDocument(
      (await s.previousDocument())!,
      expected: s.revisionToken,
    );
    expect(s.planFor(today).limit, 123);
    expect(s.positions.single.details['attachmentUri'], 'content://only-local');
    await s.open('b');
    expect(await s.previousDocument(), isNull);
  });
  test('Damaged or stale restore cannot replace live data', () async {
    final old = s.revisionToken;
    final doc = s.backupDocument();
    await s.setBudget(today, 1);
    await expectLater(
      s.restoreDocument(doc, expected: old),
      throwsA(isA<PortfolioException>()),
    );
    doc['entries'][0]['cashDelta'] = 123;
    expect(() => s.validateBackup(doc), throwsA(isA<PortfolioException>()));
    expect(s.totals.cash, 1000000);
    expect(s.planFor(today).limit, 1);
  });
  test(
    'Edit recalculates the account and never permits a negative balance',
    () async {
      final id = s.accounts.single.id;
      await s.recordPersonal(
        accountId: id,
        income: false,
        category: 'Đi lại',
        amount: 200000,
      );
      await s.recordPersonal(
        accountId: id,
        income: false,
        category: 'Nhà ở',
        amount: 600000,
      );
      final entry = s.activity[1];
      Future<void> edit(int amount) => s.recordPersonal(
        previous: entry,
        accountId: id,
        income: false,
        category: 'Đi lại',
        amount: amount,
      );
      await expectLater(edit(500000), throwsA(isA<PortfolioException>()));
      expect(s.totals.cash, 200000);
      await edit(100000);
      expect(s.activity.length, 3);
      expect(s.totals.cash, 300000);
      expect(s.planFor(today).spent, 700000);
      await expectLater(edit(1), throwsA(isA<PortfolioException>()));
    },
  );
  test('CSV preserves Vietnamese and quotes formula-like notes', () async {
    final id = s.accounts.single.id;
    await s.recordPersonal(
      accountId: id,
      income: false,
      category: 'Đi lại',
      amount: 200000,
      note: '=1+1',
    );
    final csv = activityCsv([s.activity.first], {id: 'Ví, chính'});
    expect(csv, contains('"Ví, chính"'));
    expect(csv, contains("'=1+1"));
    expect(csv, contains('200000,-200000'));
  });
  test(
    'Reminders account for payment and maturity without duplicating one day',
    () async {
      await s.createPosition(
        kind: AssetKind.bond,
        name: 'A',
        cost: 100,
        marketValue: 100,
        details: {
          'dueDate': '2030-10-02',
          'nextPayment': '2030-06-01',
          'maturityDate': '2030-10-02',
        },
      );
      expect(s.reminders.length, 2);
      final id = s.reminders.first.id;
      await s.dismissReminder(id);
      expect(s.reminders.length, 1);
      await s.restoreReminder(id);
      expect(s.reminders.length, 2);
    },
  );
  test('No false zero for SQL assets without a valuation', () {
    final a = AssetSummaryModel.fromJson({
      'assetId': 'one',
      'ownershipCategoryId': 'a',
      'assetName': 'Tủ',
      'assetTypeCode': 'OTHER',
      'currencyCode': 'VND',
      'currentValue': null,
    });
    expect(a.toEntity().hasValuation, isFalse);
  });
  test(
    'HTTP sends JWT to configured base only and ignores outdated 401s',
    () async {
      var token = 'one';
      var signedOut = false;
      final api = HttpApiClient(
        baseUrl: 'https://test.invalid/mobile',
        accessTokenProvider: () async => token,
        onUnauthorized: (_) async {
          signedOut = true;
        },
        client: MockClient((r) async {
          expect(r.url.toString(), 'https://test.invalid/mobile/api/assets');
          expect(r.headers['Authorization'], 'Bearer one');
          token = 'two';
          return http.Response('{}', 401);
        }),
      );
      addTearDown(api.close);
      await expectLater(api.get('/api/assets'), throwsException);
      await expectLater(api.get('https://other.invalid/'), throwsException);
      expect(signedOut, false);
    },
  );
}
