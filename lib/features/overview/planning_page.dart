import 'package:flutter/material.dart';
import '../portfolio/data/portfolio_store.dart';
import '../portfolio/domain/portfolio_models.dart';
import '../portfolio/domain/month_plan.dart';
import '../accounts/presentation/pages/cash_accounts_page.dart';

String _money(int v) => PortfolioAmounts.formatVnd(v);

class QuickActions extends StatelessWidget {
  const QuickActions({
    super.key,
    required this.store,
    required this.onAccounts,
  });
  final PortfolioStore store;
  final VoidCallback onAccounts;
  @override
  Widget build(BuildContext context) {
    Widget shortcut(
      String title,
      IconData icon,
      Color color,
      VoidCallback onTap,
    ) => Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: color.withValues(alpha: .12),
                foregroundColor: color,
                child: Icon(icon, size: 21),
              ),
              const SizedBox(height: 7),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        shortcut(
          'Ghi chi',
          Icons.north_east_rounded,
          Theme.of(context).colorScheme.error,
          () => openCashAction(context, store, CashAction.expense),
        ),
        shortcut(
          'Ghi thu',
          Icons.south_west_rounded,
          Theme.of(context).colorScheme.primary,
          () => openCashAction(context, store, CashAction.income),
        ),
        shortcut(
          'Tài khoản',
          Icons.account_balance_wallet_outlined,
          Theme.of(context).colorScheme.secondary,
          onAccounts,
        ),
        shortcut(
          'Ngân sách',
          Icons.pie_chart_outline_rounded,
          Theme.of(context).colorScheme.tertiary,
          () => openPlan(context, store),
        ),
      ],
    );
  }
}

void openPlan(BuildContext context, PortfolioStore store) => Navigator.of(
  context,
).push<void>(MaterialPageRoute(builder: (_) => PlanningPage(store: store)));

class SpendingPanel extends StatelessWidget {
  const SpendingPanel({
    super.key,
    required this.store,
    required this.plan,
    this.edit,
  });
  final PortfolioStore store;
  final MonthPlan plan;
  final VoidCallback? edit;
  @override
  Widget build(BuildContext context) {
    final hidden = store.balanceHidden;
    final color = plan.remaining < 0
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    final today = DateTime.now();
    final current = monthKey(plan.month) == monthKey(today);
    String money(int v) => hidden ? '••••••' : _money(v);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: edit ?? () => openPlan(context, store),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Thu chi tháng ${plan.month.month}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: edit == null ? 'Xem ngân sách' : 'Đặt ngân sách',
                    onPressed: edit ?? () => openPlan(context, store),
                    icon: Icon(
                      edit == null
                          ? Icons.arrow_forward_rounded
                          : Icons.edit_outlined,
                      size: 20,
                    ),
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (label, value, tint) in [
                    (
                      'Thu nhập',
                      plan.income,
                      Theme.of(context).colorScheme.primary,
                    ),
                    (
                      'Chi tiêu',
                      plan.spent,
                      Theme.of(context).colorScheme.error,
                    ),
                  ])
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              money(value),
                              style: TextStyle(
                                color: tint,
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              if (!hidden) ...[
                const SizedBox(height: 16),
                if (plan.limit > 0) ...[
                  LinearProgressIndicator(
                    value: plan.progress,
                    minHeight: 7,
                    borderRadius: BorderRadius.circular(8),
                    backgroundColor: Theme.of(
                      context,
                    ).colorScheme.outlineVariant,
                    color: color,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${plan.remaining < 0 ? "Vượt" : "Còn"} ${money(plan.remaining.abs())} · Hạn mức ${money(plan.limit)}',
                    style: TextStyle(color: color, fontWeight: FontWeight.w600),
                  ),
                  if (current && plan.remaining > 0)
                    Text(
                      'Còn khoảng ${money(plan.dailyAvailable(today))}/ngày đến cuối tháng.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ] else
                  Text(
                    'Đặt ngân sách chi tiêu tháng ${plan.month.month}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PlanningPage extends StatefulWidget {
  const PlanningPage({super.key, required this.store});
  final PortfolioStore store;
  @override
  State<PlanningPage> createState() => _PlanningPageState();
}

class _PlanningPageState extends State<PlanningPage> {
  DateTime month = DateUtils.dateOnly(DateTime.now());
  Future<void> _limit(MonthPlan plan, {bool saving = false}) async {
    if (widget.store.balanceHidden) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hãy hiện số dư trước khi sửa kế hoạch.')),
      );
      return;
    }
    final form = GlobalKey<FormState>();
    final label = saving ? 'Mục tiêu tiết kiệm' : 'Ngân sách';
    final previous = saving ? plan.savingsGoal : plan.limit;
    var input = previous == 0 ? '' : previous.toString();
    final amount = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text('$label tháng ${month.month}/${month.year}'),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: input,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: label,
              suffixText: '₫',
              helperText: saving
                  ? 'Nhập 0 để bỏ mục tiêu.'
                  : 'Nhập 0 để bỏ hạn mức.',
            ),
            onChanged: (s) => input = s,
            validator: (s) => (PortfolioAmounts.parseVnd(s ?? '') ?? -1) < 0
                ? 'Nhập số tiền VND hợp lệ.'
                : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) {
                Navigator.pop(ctx, PortfolioAmounts.parseVnd(input));
              }
            },
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (!mounted || amount == null) return;
    try {
      if (saving) {
        await widget.store.setSavingsGoal(plan.month, amount);
      } else {
        await widget.store.setBudget(plan.month, amount);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không thể lưu ${label.toLowerCase()}.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return Scaffold(
      appBar: AppBar(title: const Text('Ngân sách')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final p = store.planFor(month);
          final last = store.planFor(DateTime(month.year, month.month - 1));
          final diff = p.spent - last.spent;
          final current = monthKey(month) == monthKey(DateTime.now());
          void jump(int n) =>
              setState(() => month = DateTime(month.year, month.month + n));
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 660),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Tháng trước',
                        onPressed: () => jump(-1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: Text(
                          'Tháng ${month.month} / ${month.year}',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Tháng sau',
                        onPressed: () => jump(1),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  SpendingPanel(store: store, plan: p, edit: () => _limit(p)),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.flag_outlined),
                      title: const Text('Mục tiêu tiết kiệm'),
                      subtitle: store.balanceHidden
                          ? const Text('Đã ẩn số liệu')
                          : p.savingsGoal == 0
                          ? const Text(
                              'Đặt mục tiêu theo thu trừ chi của tháng',
                            )
                          : Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_money(p.savingsRecorded)} / ${_money(p.savingsGoal)}',
                                ),
                                const SizedBox(height: 6),
                                LinearProgressIndicator(
                                  value: p.savingsProgress,
                                  semanticsLabel: 'Tiến độ tiết kiệm',
                                ),
                              ],
                            ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: store.busy ? null : () => _limit(p, saving: true),
                    ),
                  ),
                  if (!current)
                    TextButton(
                      onPressed: () => setState(() => month = DateTime.now()),
                      child: const Text('Về tháng này'),
                    ),
                  if (!store.balanceHidden) ...[
                    const SizedBox(height: 10),
                    Text(
                      'Thu trừ chi    ${_money(p.net)}',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (last.spent > 0)
                      Text(
                        'Chi ${diff == 0
                            ? "bằng"
                            : diff > 0
                            ? "nhiều hơn"
                            : "ít hơn"}${diff == 0 ? "" : " ${_money(diff.abs())} so với"} cả tháng trước.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    const SizedBox(height: 22),
                    Text(
                      'Chi theo nhóm',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    if (p.spent == 0)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text('Chưa ghi khoản chi nào trong tháng này.'),
                      ),
                    for (final cat in p.ranked)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(child: Text(cat.key)),
                                Flexible(
                                  child: Text(
                                    _money(cat.value),
                                    textAlign: TextAlign.end,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 7),
                            LinearProgressIndicator(
                              value: cat.value / p.spent,
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.outlineVariant,
                              borderRadius: BorderRadius.circular(8),
                            ),
                          ],
                        ),
                      ),
                  ] else
                    const Text('Đã ẩn số liệu thu chi.'),
                  const SizedBox(height: 16),
                  Text(
                    'Ngân sách chỉ tính các khoản Ghi thu và Ghi chi. Nạp, rút, chuyển tiền, đầu tư và trả nợ được theo dõi riêng trong dòng tiền.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                      fontSize: 13,
                      height: 1.5,
                    ),
                  ),
                  if (current) ...[
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: () =>
                          openCashAction(context, store, CashAction.expense),
                      icon: const Icon(Icons.add),
                      label: const Text('Ghi chi'),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
