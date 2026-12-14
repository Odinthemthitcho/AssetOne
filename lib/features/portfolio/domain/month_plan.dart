import 'portfolio_models.dart';

const incomeCategories = ['Lương', 'Kinh doanh', 'Thưởng', 'Thu khác'];
const expenseCategories = [
  'Ăn uống',
  'Đi lại',
  'Nhà ở',
  'Mua sắm',
  'Sức khỏe',
  'Giáo dục',
  'Giải trí',
  'Chi khác',
];

String monthKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}';

/// Only explicit personal income and expenses belong to a spending plan.
/// Cash transfers, security trades, opening balances and loan payments are separate.
final class MonthPlan {
  MonthPlan(
    Iterable<LedgerEntry> entries,
    this.month,
    this.limit, {
    this.savingsGoal = 0,
  }) {
    for (final e in entries) {
      if (e.date.year != month.year || e.date.month != month.month) continue;
      if (e.type == EntryKind.income) income += e.amount;
      if (e.type == EntryKind.expense) {
        spent += e.amount;
        _categories.update(
          e.category,
          (v) => v + e.amount,
          ifAbsent: () => e.amount,
        );
      }
    }
  }
  final DateTime month;
  final int limit;
  final int savingsGoal;
  final _categories = <String, int>{};
  int spent = 0;
  int income = 0;
  int get net => income - spent;
  int get remaining => limit - spent;
  int get savingsRecorded => net > 0 ? net : 0;
  double get savingsProgress =>
      savingsGoal == 0 ? 0 : (savingsRecorded / savingsGoal).clamp(0.0, 1.0);
  double get progress => limit == 0 ? 0 : (spent / limit).clamp(0.0, 1.0);
  List<MapEntry<String, int>> get ranked =>
      _categories.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  int dailyAvailable(DateTime today) {
    if (monthKey(today) != monthKey(month) || remaining <= 0) return 0;
    return remaining ~/
        (DateTime(today.year, today.month + 1, 0).day - today.day + 1);
  }
}
