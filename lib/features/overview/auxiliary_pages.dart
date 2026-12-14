import 'package:flutter/material.dart';
import 'planning_page.dart';
import 'package:flutter/services.dart';
import '../../core/attachments/local_documents.dart';
import '../portfolio/domain/activity_csv.dart';
import '../accounts/presentation/pages/cash_accounts_page.dart';
import 'backup_page.dart';
import '../portfolio/presentation/portfolio_category_page.dart';

import '../../core/network/api_client.dart';
import '../portfolio/domain/market_history.dart';
import '../portfolio/presentation/market_history_card.dart';
import '../portfolio/data/portfolio_store.dart';
import '../portfolio/domain/portfolio_models.dart';
import '../portfolio/domain/market_quote.dart';
import '../portfolio/domain/investment_report.dart';

class AssetOneActivityPage extends StatefulWidget {
  const AssetOneActivityPage({super.key, required this.store});

  final PortfolioStore store;

  @override
  State<AssetOneActivityPage> createState() => _AssetOneActivityPageState();
}

enum _ActivityFilter {
  all('Tất cả'),
  inflow('Tiền vào'),
  outflow('Tiền ra');

  const _ActivityFilter(this.label);
  final String label;

  bool accepts(LedgerEntry entry) => switch (this) {
    all => true,
    inflow => entry.cashDelta > 0,
    outflow => entry.cashDelta < 0,
  };
}

class _AssetOneActivityPageState extends State<AssetOneActivityPage> {
  Future<void> _export(
    List<LedgerEntry> entries,
    Map<String, String> names,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Xuất giao dịch CSV?'),
        content: Text(
          'Tệp chứa số tiền, tên tài khoản và ghi chú của ${entries.length} giao dịch đã lọc. Hãy chọn nơi lưu riêng tư.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Chọn nơi lưu'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || widget.store.balanceHidden) return;
    try {
      final saved = await const MethodChannel(
        'vn.assetone.assetone/documents',
      ).invokeMethod<bool>('saveCsv', activityCsv(entries, names));
      if (mounted && saved == true) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Đã lưu tệp CSV.')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Không lưu được tệp. Hãy chọn nơi khác hoặc lọc ít giao dịch hơn.',
            ),
          ),
        );
      }
    }
  }

  String _query = '';
  DateTimeRange? _range;
  _ActivityFilter _filter = _ActivityFilter.all;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, child) {
        final accountNames = {
          for (final account in store.accounts) account.id: account.name,
        };
        String accountLabel(LedgerEntry entry) {
          final source = accountNames[entry.accountId];
          final target = accountNames[entry.targetAccountId];
          if (source != null && target != null) return '$source → $target';
          return source ?? target ?? '';
        }

        final entries = store.activity.where((entry) {
          final d = DateUtils.dateOnly(entry.date);
          if (_range != null &&
              (d.isBefore(_range!.start) || d.isAfter(_range!.end))) {
            return false;
          }
          return _filter.accepts(entry) &&
              '${entry.title} ${entry.type.label} ${accountLabel(entry)} ${entry.note}'
                  .toLowerCase()
                  .contains(_query);
        }).toList();

        return CustomScrollView(
          key: const PageStorageKey('assetone-activity'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      onChanged: (value) =>
                          setState(() => _query = value.trim().toLowerCase()),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Tìm giao dịch',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        InputChip(
                          avatar: const Icon(Icons.date_range, size: 17),
                          label: Text(
                            _range == null
                                ? 'Chọn thời gian'
                                : '${_formatDate(_range!.start)} – ${_formatDate(_range!.end)}',
                          ),
                          onDeleted: _range == null
                              ? null
                              : () => setState(() => _range = null),
                          onPressed: () async {
                            final r = await showDateRangePicker(
                              context: context,
                              firstDate: DateTime(1900),
                              lastDate: DateTime.now(),
                              initialDateRange: _range,
                            );
                            if (r != null && mounted) {
                              setState(() => _range = r);
                            }
                          },
                        ),
                        for (final filter in _ActivityFilter.values)
                          ChoiceChip(
                            label: Text(filter.label),
                            selected: _filter == filter,
                            onSelected: (selected) {
                              if (selected) setState(() => _filter = filter);
                            },
                          ),
                      ],
                    ),
                    if (LocalDocuments.available &&
                        entries.isNotEmpty &&
                        !store.balanceHidden)
                      TextButton.icon(
                        onPressed: () => _export(entries, accountNames),
                        icon: const Icon(Icons.download_outlined),
                        label: const Text('Xuất CSV'),
                      ),
                    if (entries.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          store.balanceHidden
                              ? '${entries.length} giao dịch'
                              : '${entries.length} giao dịch · Biến động tiền ${PortfolioAmounts.formatVnd(entries.fold<int>(0, (v, e) => v + e.cashDelta))}',
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (entries.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: store.activity.isEmpty
                      ? 'Chưa có giao dịch'
                      : 'Không tìm thấy giao dịch',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.builder(
                  itemCount: entries.length,
                  itemBuilder: (context, index) {
                    final entry = entries[index];
                    final date = _formatDate(entry.date);
                    final newDay =
                        index == 0 ||
                        _formatDate(entries[index - 1].date) != date;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (newDay)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                            child: Text(
                              date,
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          ),
                        _ActivityRow(
                          entry: entry,
                          onEdit:
                              store.balanceHidden ||
                                  (entry.type != EntryKind.income &&
                                      entry.type != EntryKind.expense)
                              ? null
                              : () => openCashAction(
                                  context,
                                  store,
                                  entry.type == EntryKind.income
                                      ? CashAction.income
                                      : CashAction.expense,
                                  previous: entry,
                                ),
                          accountLabel: accountLabel(entry),
                          balanceHidden: store.balanceHidden,
                        ),
                      ],
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _ActivityRow extends StatelessWidget {
  final VoidCallback? onEdit;
  const _ActivityRow({
    this.onEdit,
    required this.entry,
    required this.accountLabel,
    required this.balanceHidden,
  });

  final LedgerEntry entry;
  final String accountLabel;
  final bool balanceHidden;

  @override
  Widget build(BuildContext context) {
    final cashDelta = entry.cashDelta;
    final visibleAmount = cashDelta == 0 ? entry.amount : cashDelta;
    final prefix = cashDelta > 0 ? '+' : '';
    final amountColor = cashDelta > 0
        ? Theme.of(context).colorScheme.primary
        : Theme.of(context).colorScheme.onSurface;
    final caption = [
      entry.type.label,
      accountLabel,
      entry.note.trim(),
    ].where((text) => text.isNotEmpty).join(' · ');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              backgroundColor: Theme.of(
                context,
              ).colorScheme.surfaceContainerHighest,
              foregroundColor: amountColor,
              child: Icon(
                cashDelta > 0
                    ? Icons.south_west
                    : cashDelta < 0
                    ? Icons.north_east
                    : Icons.swap_horiz,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 2),
                  Text(caption, style: Theme.of(context).textTheme.bodySmall),
                  if (onEdit != null)
                    TextButton.icon(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 16),
                      label: const Text('Sửa giao dịch'),
                    ),
                  if (visibleAmount != 0) ...[
                    const SizedBox(height: 4),
                    Text(
                      balanceHidden
                          ? '••••••'
                          : '$prefix${PortfolioAmounts.formatVnd(visibleAmount)}',
                      style: _amountStyle(context, amountColor),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Main Market tab: each saved position gets its own chart and purchase history.
class AssetOneMarketPage extends StatefulWidget {
  const AssetOneMarketPage({
    super.key,
    required this.store,
    this.api,
    this.onRefreshPrices,
    this.refreshingPrices = false,
    this.priceStatus,
  });

  final PortfolioStore store;
  final ApiClient? api;
  final VoidCallback? onRefreshPrices;
  final bool refreshingPrices;
  final String? priceStatus;

  @override
  State<AssetOneMarketPage> createState() => _AssetOneMarketPageState();
}

class _AssetOneMarketPageState extends State<AssetOneMarketPage> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: store,
      builder: (context, child) {
        final positions = store.positions.where((position) {
          return !position.closed &&
              '${position.symbol} ${position.name} ${position.kind.label}'
                  .toLowerCase()
                  .contains(_query);
        }).toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        final entries = store.activity;
        return CustomScrollView(
          key: const PageStorageKey('assetone-market'),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thị trường & biểu đồ tài sản',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Lãi/lỗ của từng tài sản dựa trên định giá và giá vốn đã ghi nhận.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (widget.onRefreshPrices != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(44, 44),
                        ),
                        onPressed: widget.refreshingPrices
                            ? null
                            : widget.onRefreshPrices,
                        child: Text(
                          widget.refreshingPrices
                              ? 'Đang đồng bộ giá…'
                              : 'Đồng bộ giá tài sản',
                        ),
                      ),
                      if (widget.priceStatus case final status?)
                        Semantics(liveRegion: true, child: Text(status)),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      onChanged: (value) =>
                          setState(() => _query = value.trim().toLowerCase()),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Tìm theo mã hoặc tên tài sản',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '${positions.length} hồ sơ đang theo dõi',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ),
            if (positions.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _EmptyState(
                  icon: Icons.show_chart,
                  title: _query.isEmpty
                      ? 'Chưa có vị thế để theo dõi'
                      : 'Không tìm thấy vị thế',
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.builder(
                  itemCount: positions.length,
                  itemBuilder: (context, index) {
                    final position = positions[index];
                    return _SavedAssetMarketCard(
                      key: ValueKey(position.id),
                      position: position,
                      store: store,
                      entries: entries,
                      api: widget.api,
                    );
                  },
                ),
              ),
          ],
        );
      },
    );
  }
}

class _SavedAssetMarketCard extends StatelessWidget {
  const _SavedAssetMarketCard({
    super.key,
    required this.position,
    required this.store,
    required this.entries,
    this.api,
  });
  final Position position;
  final PortfolioStore store;
  final List<LedgerEntry> entries;
  final ApiClient? api;

  @override
  Widget build(BuildContext context) {
    final p = position;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hidden = store.balanceHidden;
    final profit = p.profit;
    final showsValue = !p.tracksHoldingProfit || p.hasValuation;
    final symbol = marketSymbolForPosition(p);
    final supported = supportsMarketQuote(p.kind, symbol);
    final local = <MarketObservation>[
      ...store.marketObservations(p.kind, symbol),
    ];
    // Preserve the latest actual quote stored before the history feature existed.
    if (supported && p.details['valuationMode'] != 'manual') {
      final point = MarketObservation.read({
        'observedAt': p.details['quoteObservedAt'],
        'unitPrice': p.details['quoteUnitPrice'],
      }, p.details['valuationSource'] ?? '');
      if (point != null) local.add(point);
    }
    final buys = hidden
        ? <PurchasePoint>[]
        : purchasesFor([p], entries, p.kind, symbol);
    final quantity = double.tryParse(p.quantity);
    final average =
        !hidden &&
            p.kind.isQuantityBased &&
            quantity != null &&
            quantity.isFinite &&
            quantity > 0 &&
            p.cost > 0
        ? p.cost / quantity
        : null;
    final unit =
        p.details['unit'] ??
        (p.kind == AssetKind.crypto || p.kind == AssetKind.foreignCurrency
            ? symbol
            : p.kind == AssetKind.stock
            ? 'cổ phiếu'
            : 'đơn vị');
    final recorded = hidden || supported
        ? <MarketObservation>[]
        : [
            for (final e in entries)
              if (e.positionId == p.id &&
                  e.type == EntryKind.valuation &&
                  e.amount > 0)
                MarketObservation(
                  e.date,
                  e.amount.toDouble(),
                  'Định giá do người dùng ghi nhận',
                ),
          ];
    String money(int value) =>
        hidden ? '••••••' : PortfolioAmounts.formatVnd(value);
    Widget metric(String label, String value, {Color? color}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(alpha: .12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.show_chart, color: colors.primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          [
                            p.kind.label,
                            if (symbol.isNotEmpty) symbol,
                          ].join(' · '),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              MarketHistoryCard(
                key: ValueKey('${p.id}:$symbol'),
                kind: p.kind,
                symbol: symbol,
                unit: unit,
                supported: supported,
                api: supported && !store.isDemo ? api : null,
                local: local,
                purchases: buys,
                averageCost: average,
                averageLabel: 'Giá vốn bình quân hiện tại',
                recorded: recorded,
                hidePurchases: hidden,
                demo: store.isDemo,
              ),
              const SizedBox(height: 12),
              Material(
                color: colors.primary.withValues(alpha: .07),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        p.kind == AssetKind.debt
                            ? 'Dư nợ đã ghi nhận'
                            : 'Giá trị tài sản đang nắm giữ',
                        style: theme.textTheme.bodySmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        showsValue || hidden
                            ? money(p.marketValue)
                            : 'Chờ định giá',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      if (!hidden && showsValue)
                        Text(
                          valuationLabel(p),
                          style: theme.textTheme.bodySmall,
                        ),
                      const Divider(),
                      if (p.kind.isQuantityBased)
                        metric(
                          'Số lượng',
                          hidden ? '••••••' : '${p.quantity} $unit',
                        ),
                      if (p.kind != AssetKind.debt)
                        metric('Giá vốn ghi nhận', money(p.cost)),
                      if (p.kind.isQuantityBased && average != null)
                        metric(
                          'Giá vốn bình quân / đơn vị',
                          average >= 1
                              ? money(average.round())
                              : '${average.toStringAsPrecision(6)} ₫',
                        ),
                      if (p.tracksHoldingProfit)
                        metric(
                          'Lãi/lỗ chưa thực hiện',
                          hidden
                              ? '••••••'
                              : InvestmentReport.holdingProfitLabel(p),
                          color: hidden || profit == null || profit == 0
                              ? null
                              : profit > 0
                              ? colors.primary
                              : colors.error,
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AssetOneProfilePage extends StatelessWidget {
  const AssetOneProfilePage({
    super.key,
    required this.store,
    required this.name,
    required this.email,
    required this.isGuest,
    required this.onSignOut,
    this.onDeleteAccount,
    this.onOpenAccounts,
    this.api,
  });

  final PortfolioStore store;
  final String name;
  final String email;
  final bool isGuest;
  final VoidCallback onSignOut;
  final VoidCallback? onDeleteAccount;
  final VoidCallback? onOpenAccounts;
  final ApiClient? api;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, child) => ListView(
        key: const PageStorageKey('assetone-profile'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Card(
            child: ListTile(
              contentPadding: const EdgeInsets.all(16),
              leading: CircleAvatar(
                backgroundColor: Theme.of(context).colorScheme.primary,
                foregroundColor: Theme.of(context).colorScheme.onPrimary,
                child: Icon(Icons.person_outline),
              ),
              title: Text(
                isGuest ? (store.isDemo ? 'Khách' : 'Sổ cá nhân') : name,
              ),
              subtitle: Text(
                isGuest
                    ? (store.isDemo
                          ? 'Danh mục trải nghiệm'
                          : 'Chỉ trên thiết bị này · Không có mật khẩu')
                    : email,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'Cài đặt',
              style: Theme.of(context).textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 4),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.visibility_off_outlined),
                  title: const Text('Ẩn số dư'),
                  subtitle: const Text('Ẩn các số tiền trong danh mục'),
                  value: store.balanceHidden,
                  onChanged: store.busy
                      ? null
                      : (value) => _saveChange(
                          context,
                          () => store.setBalanceHidden(value),
                        ),
                ),
                const Divider(height: 1),
                const ListTile(
                  leading: Icon(Icons.currency_exchange),
                  title: Text('Đồng tiền báo cáo'),
                  trailing: Text('VND'),
                ),
              ],
            ),
          ),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.pie_chart_outline),
                  title: const Text('Ngân sách tháng'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openPlan(context, store),
                ),
                if (!isGuest && api != null)
                  ListTile(
                    leading: const Icon(Icons.cloud_sync_outlined),
                    title: const Text('Sao lưu & khôi phục'),
                    subtitle: const Text(
                      'Lưu danh mục lên máy chủ khi bạn chọn',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BackupPage(store: store, api: api!),
                      ),
                    ),
                  ),
                if (onOpenAccounts != null) ...[
                  ListTile(
                    leading: const Icon(Icons.account_balance_wallet_outlined),
                    title: const Text('Tài khoản'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: onOpenAccounts,
                  ),
                  const Divider(height: 1),
                ],
                ListTile(
                  leading: const Icon(Icons.notifications_none),
                  title: const Text('Nhắc lịch'),
                  trailing: Badge.count(
                    count: store.reminders.length,
                    isLabelVisible: store.reminders.isNotEmpty,
                    child: const Icon(Icons.chevron_right),
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (context) =>
                          AssetOneRemindersPage(store: store, api: api),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: store.busy ? null : onSignOut,
            icon: const Icon(Icons.logout),
            label: Text(
              isGuest
                  ? (store.isDemo ? 'Thoát chế độ khách' : 'Đóng sổ cá nhân')
                  : 'Đăng xuất',
            ),
          ),
          if (onDeleteAccount != null)
            TextButton.icon(
              onPressed: store.busy ? null : onDeleteAccount,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Xóa tài khoản'),
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
            ),
        ],
      ),
    );
  }
}

class AssetOneRemindersPage extends StatelessWidget {
  const AssetOneRemindersPage({super.key, required this.store, this.api});
  final ApiClient? api;

  final PortfolioStore store;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nhắc lịch')),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, child) {
          final reminders = store.reminders;
          if (reminders.isEmpty) {
            return const _EmptyState(
              icon: Icons.event_available_outlined,
              title: 'Chưa có lịch cần nhắc',
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: reminders.length,
            itemBuilder: (context, index) {
              final reminder = reminders[index];
              final today = DateUtils.dateOnly(DateTime.now());
              final dueDate = DateUtils.dateOnly(reminder.dueDate);
              final dateLabel = dueDate.isBefore(today) ? 'Quá hạn' : 'Đến hạn';
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reminder.title,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${reminder.kind.label} · $dateLabel ${_formatDate(dueDate)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      TextButton.icon(
                        onPressed: () => Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => PortfolioPositionPage(
                              store: store,
                              positionId: reminder.positionId,
                              verificationApi: api,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Mở hồ sơ'),
                      ),
                      TextButton.icon(
                        onPressed: store.busy
                            ? null
                            : () => _saveChange(context, () async {
                                await store.dismissReminder(reminder.id);
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: const Text('Đã ẩn lời nhắc'),
                                      action: SnackBarAction(
                                        label: 'Hoàn tác',
                                        onPressed: () => _saveChange(
                                          context,
                                          () => store.restoreReminder(
                                            reminder.id,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }
                              }),
                        icon: const Icon(Icons.check),
                        label: const Text('Đánh dấu đã xem'),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 32,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _saveChange(
  BuildContext context,
  Future<void> Function() save,
) async {
  try {
    await save();
  } on Exception {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể lưu thay đổi. Vui lòng thử lại.'),
        ),
      );
    }
  }
}

TextStyle? _amountStyle(BuildContext context, Color color) => Theme.of(context)
    .textTheme
    .titleSmall
    ?.copyWith(fontFamily: 'Outfit', fontWeight: FontWeight.w500, color: color);

String _formatDate(DateTime date) =>
    '${date.day.toString().padLeft(2, '0')}/'
    '${date.month.toString().padLeft(2, '0')}/${date.year}';
