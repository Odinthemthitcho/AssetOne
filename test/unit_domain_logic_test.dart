import 'package:assetone/features/portfolio/domain/activity_csv.dart';
import 'package:assetone/features/portfolio/domain/investment_report.dart';
import 'package:assetone/features/portfolio/domain/month_plan.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('PortfolioAmounts', () {
    test('parseVnd parses plain, grouped and signed integers safely', () {
      expect(PortfolioAmounts.parseVnd('1500000'), 1500000);
      expect(PortfolioAmounts.parseVnd('1.500.000'), 1500000);
      expect(PortfolioAmounts.parseVnd('  -25.000 '), -25000);
      expect(PortfolioAmounts.parseVnd('0'), 0);
      expect(PortfolioAmounts.parseVnd('9007199254740991'), 9007199254740991);
      expect(PortfolioAmounts.parseVnd('9007199254740992'), isNull);
      expect(PortfolioAmounts.parseVnd('1.50.000'), isNull);
      expect(PortfolioAmounts.parseVnd('12,5'), isNull);
      expect(PortfolioAmounts.parseVnd('abc'), isNull);
    });

    test('parseDecimal normalizes Vietnamese comma and grouped separators', () {
      expect(PortfolioAmounts.parseDecimal('12,5'), '12.5');
      expect(PortfolioAmounts.parseDecimal('1.250,75'), '1250.75');
      expect(PortfolioAmounts.parseDecimal('1.000.000'), '1000000');
      expect(PortfolioAmounts.parseDecimal('0.00000001'), '0.00000001');
      expect(PortfolioAmounts.parseDecimal('1,2,3'), isNull);
      expect(PortfolioAmounts.parseDecimal('1.23,4'), isNull);
      expect(PortfolioAmounts.parseDecimal(''), isNull);
    });

    test('product rounds half-up with optional FX conversion rate', () {
      expect(PortfolioAmounts.product('100', '25500'), 2550000);
      expect(PortfolioAmounts.product('0,5', '3'), 2);
      expect(PortfolioAmounts.product('2,5', '100', '25400'), 6350000);
      expect(
        () => PortfolioAmounts.product('bad', '100'),
        throwsFormatException,
      );
    });

    test('simpleInterest calculates exact 365-day VND interest', () {
      expect(PortfolioAmounts.simpleInterest(100000000, '6,5', 365), 6500000);
      expect(PortfolioAmounts.simpleInterest(100000000, '6', 30), 493151);
      expect(PortfolioAmounts.simpleInterest(100000000, '0', 180), 0);
      expect(
        () => PortfolioAmounts.simpleInterest(-1, '5', 30),
        throwsFormatException,
      );
      expect(
        () => PortfolioAmounts.simpleInterest(1000, '-5', 30),
        throwsFormatException,
      );
      expect(
        () => PortfolioAmounts.simpleInterest(1000, '5', -1),
        throwsFormatException,
      );
    });

    test('ownedShare enforces (0, 100] percent bounds', () {
      expect(PortfolioAmounts.ownedShare(1000000000, '50'), 500000000);
      expect(PortfolioAmounts.ownedShare(1000000000, '33,33'), 333300000);
      expect(PortfolioAmounts.ownedShare(1000000000, '100'), 1000000000);
      expect(
        () => PortfolioAmounts.ownedShare(1000, '0'),
        throwsFormatException,
      );
      expect(
        () => PortfolioAmounts.ownedShare(1000, '100,01'),
        throwsFormatException,
      );
      expect(
        () => PortfolioAmounts.ownedShare(-1000, '50'),
        throwsFormatException,
      );
    });

    test('formatVnd and formatInteger group digits with Vietnamese dots', () {
      expect(PortfolioAmounts.formatVnd(0), '0 ₫');
      expect(PortfolioAmounts.formatVnd(1250000), '1.250.000 ₫');
      expect(PortfolioAmounts.formatVnd(-50000), '-50.000 ₫');
      expect(PortfolioAmounts.formatInteger(1000000000), '1.000.000.000');
    });

    test('PortfolioDecimal preserves fixed precision arithmetic', () {
      final a = PortfolioDecimal.parse('0.1');
      final b = PortfolioDecimal.parse('0.2');
      expect((a + b).toString(), '0.3');
      expect((b - a).toString(), '0.1');
      expect((a - a).isZero, isTrue);
      expect(a.compareTo(b), lessThan(0));
    });
  });

  group('MonthPlan', () {
    test('tracks income, expense ranking, savings goal and daily budget', () {
      final month = DateTime(2026, 12, 1);
      final entries = [
        LedgerEntry(
          id: 'e1',
          type: EntryKind.income,
          title: 'Lương tháng 12',
          amount: 25000000,
          cashDelta: 25000000,
          date: DateTime(2026, 12, 5),
          category: 'Lương',
        ),
        LedgerEntry(
          id: 'e2',
          type: EntryKind.expense,
          title: 'Tiền nhà',
          amount: 6000000,
          cashDelta: -6000000,
          date: DateTime(2026, 12, 6),
          category: 'Nhà ở',
        ),
        LedgerEntry(
          id: 'e3',
          type: EntryKind.expense,
          title: 'Ăn trưa',
          amount: 2000000,
          cashDelta: -2000000,
          date: DateTime(2026, 12, 10),
          category: 'Ăn uống',
        ),
        LedgerEntry(
          id: 'e4',
          type: EntryKind.expense,
          title: 'Chi tháng trước',
          amount: 9000000,
          cashDelta: -9000000,
          date: DateTime(2026, 11, 20),
          category: 'Nhà ở',
        ),
      ];

      final plan = MonthPlan(entries, month, 10000000, savingsGoal: 20000000);
      expect(plan.income, 25000000);
      expect(plan.spent, 8000000);
      expect(plan.net, 17000000);
      expect(plan.remaining, 2000000);
      expect(plan.progress, closeTo(0.8, 0.0001));
      expect(plan.savingsRecorded, 17000000);
      expect(plan.savingsProgress, closeTo(0.85, 0.0001));
      expect(plan.ranked.map((e) => e.key).toList(), ['Nhà ở', 'Ăn uống']);
      expect(plan.dailyAvailable(DateTime(2026, 12, 22)), 200000);
      expect(plan.dailyAvailable(DateTime(2026, 11, 22)), 0);
    });

    test('handles zero limits and overspending gracefully', () {
      final month = DateTime(2026, 12, 1);
      final plan = MonthPlan(
        [
          LedgerEntry(
            id: 'e1',
            type: EntryKind.expense,
            title: 'Mua sắm',
            amount: 5000000,
            cashDelta: -5000000,
            date: DateTime(2026, 12, 2),
            category: 'Mua sắm',
          ),
        ],
        month,
        0,
      );
      expect(plan.progress, 0);
      expect(plan.savingsRecorded, 0);
      expect(plan.savingsProgress, 0);
      expect(plan.dailyAvailable(DateTime(2026, 12, 2)), 0);
    });
  });

  group('activityCsv', () {
    test('sanitizes formula injection prefixes, newlines and quotes', () {
      final csv = activityCsv(
        [
          LedgerEntry(
            id: 'e1',
            type: EntryKind.expense,
            title: '=SUM(A1:A2)',
            amount: 50000,
            cashDelta: -50000,
            date: DateTime(2026, 12, 14),
            category: '+Ăn uống',
            accountId: 'acc-1',
            note: 'Ghi chú "đặc biệt"\n@cmd',
          ),
        ],
        {'acc-1': '-Ví chính'},
      );
      expect(csv.startsWith('\uFEFFNgày,Loại,Nhóm,Diễn giải'), isTrue);
      expect(csv, contains('"\'=SUM(A1:A2)"'));
      expect(csv, contains('"\'+Ăn uống"'));
      expect(csv, contains('"\'-Ví chính"'));
      expect(csv, contains('"Ghi chú ""đặc biệt"" @cmd"'));
    });
  });

  group('InvestmentReport', () {
    test('handles missing valuation, missing cost basis and negative ROI', () {
      final now = DateTime(2026, 12, 14);
      final losingStock = Position(
        id: 'p1',
        kind: AssetKind.stock,
        name: 'VNM',
        symbol: 'VNM',
        quantity: '100',
        cost: 10000000,
        marketValue: 8500000,
        acquiredAt: now,
        updatedAt: now,
        details: {'valuationMode': 'manual'},
      );
      final pendingStock = Position(
        id: 'p2',
        kind: AssetKind.stock,
        name: 'MWG',
        symbol: 'MWG',
        quantity: '50',
        cost: 3000000,
        marketValue: 3000000,
        acquiredAt: now,
        updatedAt: now,
        details: {'valuationMode': 'pending'},
      );
      final zeroCostAsset = Position(
        id: 'p3',
        kind: AssetKind.realEstate,
        name: 'Đất thừa kế',
        symbol: '',
        quantity: '1',
        cost: 0,
        marketValue: 500000000,
        acquiredAt: now,
        updatedAt: now,
        details: {'valuationMode': 'manual'},
      );

      expect(
        InvestmentReport.holdingProfitLabel(losingStock),
        '-1.500.000 ₫ (-15,00%)',
      );
      expect(InvestmentReport.holdingProfitLabel(pendingStock), 'Chờ định giá');
      expect(
        InvestmentReport.holdingProfitLabel(zeroCostAsset),
        'Thiếu giá vốn',
      );

      final report = InvestmentReport.read(
        [losingStock, pendingStock, zeroCostAsset],
        [
          LedgerEntry(
            id: 's1',
            type: EntryKind.sale,
            title: 'Bán cổ phiếu',
            amount: 5000000,
            cashDelta: 5000000,
            date: now,
            realizedProfit: null,
          ),
        ],
      );
      expect(report.unknownPositions, 2);
      expect(report.unknownExits, 1);
      expect(report.returnBasisPoints, isNull);
    });
  });
}
