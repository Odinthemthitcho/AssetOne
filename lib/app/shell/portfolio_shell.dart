import 'dart:async';
import '../../features/overview/planning_page.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../../features/verification/verification_page.dart';
import '../../features/accounts/presentation/pages/cash_accounts_page.dart';
import '../../features/auth/data/local_auth.dart';
import '../../features/overview/auxiliary_pages.dart';
import '../../features/portfolio/data/portfolio_store.dart';
import '../../features/portfolio/data/market_valuation.dart';
import '../../features/portfolio/domain/portfolio_models.dart';
import '../../features/portfolio/domain/investment_report.dart';
import '../../features/portfolio/presentation/portfolio_category_page.dart';
import '../../features/assets/domain/entities/asset_summary.dart';
import '../../features/assets/presentation/controllers/assets_controller.dart';
import '../../features/portfolio/presentation/portfolio_form_page.dart';

class PortfolioShell extends StatefulWidget {
  const PortfolioShell({
    required this.store,
    required this.profile,
    required this.demo,
    required this.onSignOut,
    this.onDeleteAccount,
    super.key,
    this.assetsController,
    this.verificationApi,
  });

  final PortfolioStore store;
  final LocalProfile profile;
  final bool demo;
  final VoidCallback onSignOut;
  final VoidCallback? onDeleteAccount;
  final AssetsController? assetsController;
  final ApiClient? verificationApi;

  @override
  State<PortfolioShell> createState() => _PortfolioShellState();
}

class _PortfolioShellState extends State<PortfolioShell>
    with WidgetsBindingObserver {
  int _index = 0;
  PortfolioStore get _store => widget.store;

  Timer? _marketTimer;
  bool _marketBusy = false;
  bool _foreground = true;
  bool get _autoMarket => _store.autoMarket;
  String? _marketStatus;

  bool get _marketAvailable =>
      widget.verificationApi != null && !widget.demo && !widget.profile.isGuest;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _foreground =
        WidgetsBinding.instance.lifecycleState == null ||
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    _marketTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      if (_autoMarket && _foreground) _requestMarketRefresh();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _autoMarket && _foreground) _requestMarketRefresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground && _autoMarket) _requestMarketRefresh();
  }

  @override
  void dispose() {
    _marketTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _requestMarketRefresh() => unawaited(_refreshMarket());

  void _selectTab(int index) {
    setState(() => _index = index);
    if (index == 1 && _autoMarket) _requestMarketRefresh();
  }

  Future<void> _refreshMarket() async {
    if (!mounted || !_marketAvailable || _marketBusy || !_foreground) return;
    setState(() {
      _marketBusy = true;
      _marketStatus = null;
    });
    try {
      final result = await refreshPortfolioMarket(
        _store,
        widget.verificationApi!,
        active: () => mounted && _foreground,
      );
      if (mounted) {
        setState(
          () => _marketStatus = result.updated + result.failed == 0
              ? null
              : '${result.updated} đã đồng bộ · ${result.failed} chưa lấy được giá',
        );
      }
    } on ApiException catch (error) {
      if (mounted) {
        setState(() {
          _marketStatus = error.statusCode == 401
              ? 'Phiên đăng nhập đã hết hạn. Đăng nhập lại để đồng bộ.'
              : 'Không đồng bộ được. Giữ nguyên dữ liệu.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _marketStatus =
              'Không đồng bộ được. Giữ nguyên dữ liệu đã ghi nhận.',
        );
      }
    } finally {
      if (mounted) setState(() => _marketBusy = false);
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => page));

  void _openAccounts() => _push(
    CashAccountsPage(store: _store, verificationApi: widget.verificationApi),
  );

  void _showCategory(AssetKind kind) => _push(
    PortfolioCategoryPage(
      store: _store,
      kind: kind,
      verificationApi: widget.verificationApi,
    ),
  );

  Future<void> _search() async {
    final found = await showSearch<Position?>(
      context: context,
      delegate: _FindPosition(_store),
    );
    if (found != null && mounted) {
      _push(
        PortfolioPositionPage(
          store: _store,
          positionId: found.id,
          verificationApi: widget.verificationApi,
        ),
      );
    }
  }

  Future<void> _create() async {
    final kind = await showModalBottomSheet<AssetKind>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => FractionallySizedBox(
        heightFactor: .8,
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            children: [
              Text('Tạo mới', style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: const Text('Tài khoản'),
                onTap: () {
                  Navigator.pop(context);
                  _push(
                    CashAccountsPage(
                      store: _store,
                      startCreating: true,
                      verificationApi: widget.verificationApi,
                    ),
                  );
                },
              ),
              for (final action in [
                CashAction.expense,
                CashAction.income,
                if (_store.accounts.length >= 2) CashAction.transfer,
              ])
                ListTile(
                  leading: Icon(action.icon),
                  title: Text(action.label),
                  onTap: () {
                    Navigator.pop(context);
                    openCashAction(this.context, _store, action);
                  },
                ),
              for (final kind in AssetKind.values)
                ListTile(
                  leading: Icon(_kindIcon(kind)),
                  title: Text(kind.label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(context, kind),
                ),
            ],
          ),
        ),
      ),
    );
    if (kind != null && mounted) {
      _push(
        PortfolioFormPage(
          store: _store,
          kind: kind,
          verificationApi: widget.verificationApi,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        _shell(context, wide: constraints.maxWidth >= 840),
  );

  Widget _shell(BuildContext context, {required bool wide}) {
    final title = ['AssetOne', 'Thị trường', 'Giao dịch', 'Cá nhân'][_index];
    return Scaffold(
      appBar: AppBar(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        actions: [
          if (_index == 0) ...[
            IconButton(
              tooltip: 'Tìm tài sản',
              onPressed: _search,
              icon: const Icon(Icons.search_rounded),
            ),
            IconButton(
              tooltip: 'Trung tâm xác minh',
              icon: const Icon(Icons.verified_user_outlined),
              onPressed: () => _push(
                VerificationCenterPage(
                  store: _store,
                  api: widget.verificationApi,
                ),
              ),
            ),
            ListenableBuilder(
              listenable: _store,
              builder: (context, _) => IconButton(
                tooltip: 'Nhắc hạn',
                onPressed: () => _push(
                  AssetOneRemindersPage(
                    store: _store,
                    api: widget.verificationApi,
                  ),
                ),
                icon: Badge(
                  isLabelVisible: _store.reminders.isNotEmpty,
                  child: const Icon(Icons.notifications_none_rounded),
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
        ],
      ),
      body: Row(
        children: [
          if (wide)
            NavigationRail(
              selectedIndex: _index,
              onDestinationSelected: _selectTab,
              labelType: NavigationRailLabelType.all,
              leading: IconButton.filled(
                tooltip: 'Tạo',
                onPressed: _create,
                icon: const Icon(Icons.add),
              ),
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.layers_outlined),
                  label: Text('Tài sản'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.show_chart),
                  label: Text('Thị trường'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.swap_horiz),
                  label: Text('Giao dịch'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.person_outline),
                  label: Text('Cá nhân'),
                ),
              ],
            ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 780),
                child: IndexedStack(
                  index: _index,
                  children: [
                    _Dashboard(
                      store: _store,
                      demo: widget.demo,
                      assetsController: widget.assetsController,
                      onAccounts: _openAccounts,
                      onCategory: _showCategory,
                      onActivity: () => setState(() => _index = 2),
                      onReminders: () => _push(
                        AssetOneRemindersPage(
                          store: _store,
                          api: widget.verificationApi,
                        ),
                      ),
                      market: !_marketAvailable
                          ? null
                          : Card(
                              child: Column(
                                children: [
                                  ListTile(
                                    leading: IconButton(
                                      tooltip: 'Đồng bộ giá thị trường',
                                      onPressed: _marketBusy
                                          ? null
                                          : _requestMarketRefresh,
                                      icon: const Icon(Icons.sync),
                                    ),
                                    title: const Text('Tự cập nhật giá'),
                                    subtitle: Text(
                                      _marketStatus ??
                                          'Mỗi 5 phút khi mở ứng dụng',
                                    ),
                                    trailing: Switch(
                                      value: _autoMarket,
                                      onChanged: (value) async {
                                        try {
                                          await _store.setAutoMarket(value);
                                          if (mounted) {
                                            setState(() {});
                                            if (value) _requestMarketRefresh();
                                          }
                                        } catch (_) {
                                          if (mounted) {
                                            setState(
                                              () => _marketStatus =
                                                  'Không lưu được tùy chọn.',
                                            );
                                          }
                                        }
                                      },
                                    ),
                                  ),
                                  if (_marketBusy)
                                    const LinearProgressIndicator(),
                                ],
                              ),
                            ),
                    ),
                    AssetOneMarketPage(
                      store: _store,
                      api: _marketAvailable && _index == 1
                          ? widget.verificationApi
                          : null,
                      onRefreshPrices: _marketAvailable && _index == 1
                          ? _requestMarketRefresh
                          : null,
                      refreshingPrices: _marketBusy,
                      priceStatus: _marketStatus,
                    ),
                    AssetOneActivityPage(store: _store),
                    AssetOneProfilePage(
                      store: _store,
                      api: widget.verificationApi,
                      name: widget.profile.name,
                      email: widget.profile.email,
                      isGuest: widget.profile.isGuest,
                      onSignOut: widget.onSignOut,
                      onDeleteAccount: widget.onDeleteAccount,
                      onOpenAccounts: _openAccounts,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : SafeArea(
              top: false,
              child: Material(
                color: Theme.of(context).colorScheme.surface,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      _tab(0, Icons.layers_outlined, 'Tài sản'),
                      _tab(1, Icons.show_chart, 'Thị trường'),
                      Expanded(
                        child: Center(
                          heightFactor: 1,
                          child: IconButton.filled(
                            tooltip: 'Tạo',
                            onPressed: _create,
                            icon: const Icon(Icons.add),
                          ),
                        ),
                      ),
                      _tab(2, Icons.swap_horiz, 'Giao dịch'),
                      _tab(3, Icons.person_outline, 'Cá nhân'),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  Widget _tab(int index, IconData icon, String label) {
    final colors = Theme.of(context).colorScheme;
    final color = index == _index ? colors.primary : colors.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        selected: index == _index,
        button: true,
        child: InkWell(
          onTap: () => _selectTab(index),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, color: color, size: 22),
                const SizedBox(height: 4),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: Theme.of(
                    context,
                  ).textTheme.labelSmall?.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

const _groups = [
  (
    'Chứng khoán & đầu tư tài chính',
    [AssetKind.stock, AssetKind.etf, AssetKind.bond, AssetKind.fund],
  ),
  ('Tiền & thanh khoản', [AssetKind.deposit, AssetKind.foreignCurrency]),
  ('Tài sản thay thế', [AssetKind.crypto, AssetKind.metal]),
  ('Bất động sản & phương tiện', [AssetKind.realEstate, AssetKind.vehicle]),
  ('Bảo vệ & dài hạn', [AssetKind.retirement, AssetKind.insurance]),
  ('Tài sản khác', [AssetKind.other]),
  ('Nghĩa vụ tài chính', [AssetKind.debt]),
];

const _chartColors = [
  AppColors.accent,
  Color(0xff72b999),
  Color(0xff72a4ee),
  Color(0xffb09ae7),
  Color(0xfff2c37b),
  Color(0xffe89086),
  Color(0xff83c5be),
];

IconData _kindIcon(AssetKind kind) => switch (kind) {
  AssetKind.stock => Icons.candlestick_chart_outlined,
  AssetKind.etf => Icons.grid_view_rounded,
  AssetKind.bond => Icons.description_outlined,
  AssetKind.fund => Icons.pie_chart_outline,
  AssetKind.crypto => Icons.currency_bitcoin,
  AssetKind.realEstate => Icons.apartment,
  AssetKind.deposit => Icons.savings_outlined,
  AssetKind.foreignCurrency => Icons.currency_exchange,
  AssetKind.metal => Icons.diamond_outlined,
  AssetKind.vehicle => Icons.directions_car_outlined,
  AssetKind.retirement => Icons.emoji_people,
  AssetKind.insurance => Icons.verified_user_outlined,
  AssetKind.other => Icons.category_outlined,
  AssetKind.debt => Icons.request_quote_outlined,
};

class _Dashboard extends StatelessWidget {
  const _Dashboard({
    required this.store,
    required this.demo,
    required this.onAccounts,
    required this.onCategory,
    required this.onActivity,
    required this.onReminders,
    this.market,
    this.assetsController,
  });

  final PortfolioStore store;
  final bool demo;
  final AssetsController? assetsController;
  final VoidCallback onAccounts;
  final ValueChanged<AssetKind> onCategory;
  final VoidCallback onActivity;
  final VoidCallback onReminders;
  final Widget? market;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, ?assetsController]),
    builder: (context, child) {
      final totals = store.totals;
      final hidden = store.balanceHidden;
      final history = store.history;

      String money(int amount) =>
          hidden ? '••••••' : PortfolioAmounts.formatVnd(amount);

      // Chỉ loại trùng khi hai nguồn thực sự dùng cùng ID.
      // Không so sánh theo tên vì hai tài sản khác nhau có thể trùng tên.
      final localRecordIds = <String>{
        for (final position in store.positions) position.id,
        for (final account in store.accounts) account.id,
      };

      // Bỏ bản ghi demo và ID đã có trong danh mục cục bộ.
      final serverAssetsForDisplay = !demo && assetsController != null
          ? assetsController!.items
                .where(
                  (asset) =>
                      !asset.isDemo && !localRecordIds.contains(asset.id),
                )
                .toList(growable: false)
          : const <AssetSummary>[];

      final localAssets = _ExactVndAmount.fromInt(totals.assets);
      final investment = InvestmentReport.read(store.positions, store.activity);
      final now = DateTime.now();
      final month = store.activity.where(
        (entry) =>
            entry.type != EntryKind.openingCash &&
            entry.date.year == now.year &&
            entry.date.month == now.month,
      );
      final income = month
          .where((e) => e.cashDelta > 0)
          .fold(BigInt.zero, (sum, e) => sum + BigInt.from(e.cashDelta));
      final expense = month
          .where((e) => e.cashDelta < 0)
          .fold(BigInt.zero, (sum, e) => sum - BigInt.from(e.cashDelta));

      String amount(BigInt value) =>
          hidden ? '••••••' : InvestmentReport.formatVnd(value);

      final allocation = <(String, _ExactVndAmount)>[
        for (final (index, group) in _groups.indexed.take(6))
          (
            group.$1,
            _ExactVndAmount.fromInt(
              group.$2.fold<int>(
                index == 1 ? totals.cash : 0,
                (sum, kind) => sum + (totals.byKind[kind] ?? 0),
              ),
            ),
          ),
      ];
      Future<void> toggle() async {
        try {
          await store.setBalanceHidden(!hidden);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Không thể lưu tùy chọn hiển thị.')),
            );
          }
        }
      }

      return ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 22),
        children: [
          if (demo)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'DỮ LIỆU MINH HỌA · DANH MỤC KHÁCH',
                style: TextStyle(
                  fontSize: 10,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  letterSpacing: 1,
                ),
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(18, 8, 16, 18),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Theme.of(context).colorScheme.primaryContainer,
                  Theme.of(context).colorScheme.surface,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'TÀI SẢN RÒNG',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.2,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: hidden ? 'Hiện số dư' : 'Ẩn số dư',
                      onPressed: store.busy ? null : toggle,
                      icon: Icon(
                        hidden
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined,
                      ),
                    ),
                  ],
                ),
                Text(
                  money(totals.netWorth),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (!hidden && history.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: SizedBox(
                      height: 40,
                      child: CustomPaint(
                        painter: _NetWorthChart(
                          history,
                          Theme.of(context).colorScheme.primary,
                          Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 20,
                  runSpacing: 8,
                  children: [
                    _line('Tổng tài sản', money(totals.assets)),
                    _line('Dư nợ', money(totals.debts)),
                  ],
                ),
                if (assetsController != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Tính theo sổ trên thiết bị',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          QuickActions(store: store, onAccounts: onAccounts),
          if (store.accounts.isEmpty)
            Card(
              child: ListTile(
                leading: const Icon(Icons.add_card),
                title: const Text('Tạo tài khoản đầu tiên'),
                subtitle: const Text(
                  'Ghi số dư ban đầu để bắt đầu theo dõi thu chi.',
                ),
                onTap: () => openCashAction(context, store, CashAction.create),
              ),
            ),
          if (store.reminders.isNotEmpty &&
              store.reminders.first.dueDate.isBefore(
                DateTime(now.year, now.month, now.day + 8),
              ))
            Card(
              child: ListTile(
                leading: const Icon(
                  Icons.event_available,
                  color: Color(0xffffc782),
                ),
                title: Text(store.reminders.first.title),
                subtitle: Text(
                  '${store.reminders.first.dueDate.isBefore(DateUtils.dateOnly(now)) ? "Quá hạn" : "Đến hạn"} · ${MaterialLocalizations.of(context).formatShortDate(store.reminders.first.dueDate)}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: onReminders,
              ),
            ),
          SpendingPanel(store: store, plan: store.planFor(now)),
          ?market,
          const SizedBox(height: 8),
          if (!demo &&
              assetsController != null &&
              (serverAssetsForDisplay.isNotEmpty ||
                  assetsController!.failure != null))
            _serverAssetsPanel(
              context,
              hidden: hidden,
              items: serverAssetsForDisplay,
            ),
          _panel(context, 'Danh mục của tôi', [
            for (final (i, g) in _groups.indexed)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                shape: const Border(),
                collapsedShape: const Border(),
                title: Text(
                  g.$1,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                subtitle: Text(
                  money(
                    g.$2.fold<int>(
                      i == 1 ? totals.cash : 0,
                      (sum, k) => sum + (totals.byKind[k] ?? 0),
                    ),
                  ),
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                children: [
                  if (i == 1)
                    _item(
                      icon: Icons.account_balance_wallet_outlined,
                      title: 'Tài khoản',
                      value: money(totals.cash),
                      onTap: onAccounts,
                    ),
                  for (final k in g.$2)
                    _item(
                      icon: _kindIcon(k),
                      title: k.label,
                      value: money(totals.byKind[k] ?? 0),
                      onTap: () => onCategory(k),
                    ),
                ],
              ),
          ]),
          _panel(context, 'Phân bổ danh mục', [
            if (localAssets.isPositive && !hidden) ...[
              Center(
                child: SizedBox.square(
                  dimension: 132,
                  child: CustomPaint(
                    painter: _AllocationChart(
                      allocation
                          .map((item) => item.$2.ratioOf(localAssets))
                          .toList(),
                    ),
                    child: Center(
                      child: Text(
                        '${allocation.where((item) => item.$2.isPositive).length}\nnhóm',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              for (final (index, item) in allocation.indexed)
                if (item.$2.isPositive)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(
                      children: [
                        Icon(Icons.circle, color: _chartColors[index], size: 8),
                        const SizedBox(width: 8),
                        Expanded(child: Text(item.$1)),
                        Text(
                          InvestmentReport.formatPercentage(
                            InvestmentReport.percentageBasisPoints(
                              item.$2.coefficient,
                              localAssets.coefficient,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
            ] else
              Text(hidden ? 'Đã ẩn số liệu' : 'Thêm tài sản để xem phân bổ.'),
          ]),
          _panel(context, 'Dòng tiền tháng này', [
            Wrap(
              spacing: 18,
              runSpacing: 12,
              children: [
                _line('Tiền vào', amount(income)),
                _line('Tiền ra', amount(expense)),
                _line('Dòng tiền ròng', amount(income - expense)),
              ],
            ),
          ]),
          if (investment.basis > BigInt.zero ||
              investment.unknownExits > 0 ||
              investment.unknownPositions > 0)
            _panel(context, 'Hiệu quả tài sản', [
              Wrap(
                spacing: 18,
                runSpacing: 12,
                children: [
                  _line('Lãi/lỗ đã thực hiện', amount(investment.realized)),
                  _line(
                    'Lãi/lỗ chưa thực hiện',
                    switch (investment.unrealized) {
                      final value? => amount(value),
                      _ => hidden ? '••••••' : 'Chưa đủ dữ liệu',
                    },
                  ),
                  if (investment.returnBasisPoints case final rate?)
                    _line(
                      'Lợi nhuận trên giá vốn',
                      hidden
                          ? '••••••'
                          : InvestmentReport.formatPercentage(rate),
                    ),
                ],
              ),
              if (investment.unknownExits > 0)
                Text(
                  '${investment.unknownExits} giao dịch cũ chưa có giá vốn để tính tỷ suất.',
                ),
              if (investment.unknownPositions > 0)
                Text(
                  '${investment.unknownPositions} tài sản còn thiếu định giá hoặc giá vốn.',
                ),
            ]),
          if (!hidden && history.length > 1)
            _panel(context, 'Tài sản ròng trên thiết bị', [
              Semantics(
                label:
                    'Từ ${money(history.first.netWorth)} đến ${money(history.last.netWorth)}',
                child: SizedBox(
                  width: double.infinity,
                  height: 96,
                  child: CustomPaint(
                    painter: _NetWorthChart(
                      history,
                      Theme.of(context).colorScheme.primary,
                      Theme.of(context).colorScheme.outlineVariant,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    MaterialLocalizations.of(
                      context,
                    ).formatShortDate(history.first.date),
                  ),
                  Text(
                    MaterialLocalizations.of(
                      context,
                    ).formatShortDate(history.last.date),
                  ),
                ],
              ),
            ]),
          _panel(
            context,
            'Hoạt động gần đây',
            [
              if (store.activity.isEmpty) const Text('Chưa có giao dịch.'),
              for (final entry in store.activity.take(5))
                ListTile(
                  minTileHeight: 48,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    entry.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    '${entry.date.day}/${entry.date.month}/${entry.date.year}',
                  ),
                  trailing: Text(
                    money(
                      entry.cashDelta == 0 ? entry.amount : entry.cashDelta,
                    ),
                  ),
                ),
            ],
            action: TextButton(
              onPressed: onActivity,
              child: const Text('Xem tất cả'),
            ),
          ),
        ],
      );
    },
  );

  Widget _serverAssetsPanel(
    BuildContext context, {
    required bool hidden,
    required List<AssetSummary> items,
  }) {
    final controller = assetsController!;
    final content = <Widget>[];

    if (controller.isLoading && items.isEmpty) {
      content.add(
        const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      );
    } else if (controller.failure != null && items.isEmpty) {
      content.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(controller.failure!.message),
            TextButton.icon(
              onPressed: controller.isLoading ? null : () => controller.load(),
              icon: const Icon(Icons.refresh),
              label: const Text('Thử tải lại'),
            ),
          ],
        ),
      );
    } else if (items.isEmpty) {
      content.add(const Text('Chưa có tài sản nào trên máy chủ.'));
    } else {
      for (final asset in items) {
        final exactValue = _ExactVndAmount.tryParse(asset.value);
        final formattedValue = exactValue?.formatNumber() ?? asset.value;
        content.add(
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              Icons.account_balance_wallet_outlined,
              color: Theme.of(context).colorScheme.primary,
            ),
            title: Text(
              asset.name,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            subtitle: Text(asset.assetTypeCode),
            trailing: Text(
              hidden
                  ? '••••••'
                  : !asset.hasValuation
                  ? 'Chưa định giá'
                  : '$formattedValue ${asset.currencyCode}',
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ),
        );
      }
    }

    if (controller.isLoading && items.isNotEmpty) {
      content.add(const LinearProgressIndicator());
    }

    if (controller.failure != null && items.isNotEmpty) {
      content.add(
        Text(
          controller.failure!.message,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return _panel(
      context,
      'Tài sản từ máy chủ',
      content,
      action: IconButton(
        tooltip: 'Làm mới tài sản',
        onPressed: controller.isLoading ? null : () => controller.load(),
        icon: const Icon(Icons.refresh),
      ),
    );
  }

  Widget _line(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      const SizedBox(height: 3),
      Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
    ],
  );

  Widget _panel(
    BuildContext context,
    String title,
    List<Widget> content, {
    Widget? action,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                ?action,
              ],
            ),
            const SizedBox(height: 10),
            ...content,
          ],
        ),
      ),
    ),
  );

  Widget _item({
    required IconData icon,
    required String title,
    required String value,
    required VoidCallback onTap,
  }) => ListTile(
    minTileHeight: 44,
    contentPadding: EdgeInsets.zero,
    minLeadingWidth: 20,
    leading: Icon(icon, size: 20),
    title: Text(title),
    subtitle: Text(value),
    trailing: const Icon(Icons.chevron_right, size: 18),
    onTap: onTap,
  );
}

class _AllocationChart extends CustomPainter {
  const _AllocationChart(this.shares);
  final List<double> shares;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = (Offset.zero & size).deflate(9);
    var start = -math.pi / 2;
    for (final (index, share) in shares.indexed) {
      final sweep = share * 2 * math.pi;
      if (sweep > 0) {
        final gap = sweep < .07 || share >= .999 ? 0.0 : .025;
        final paint = Paint()
          ..color = _chartColors[index]
          ..style = PaintingStyle.stroke
          ..strokeWidth = 14;
        canvas.drawArc(ring, start + gap, sweep - 2 * gap, false, paint);
        start += sweep;
      }
    }
  }

  @override
  bool shouldRepaint(_AllocationChart oldDelegate) =>
      oldDelegate.shares != shares;
}

class _NetWorthChart extends CustomPainter {
  const _NetWorthChart(this.history, this.line, this.grid);
  final Color line;
  final Color grid;
  final List<PortfolioSnapshot> history;

  @override
  void paint(Canvas canvas, Size size) {
    final values = history.map((snapshot) => snapshot.netWorth);
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final start = history.first.date.millisecondsSinceEpoch;
    final dateRange = math.max(
      1,
      history.last.date.millisecondsSinceEpoch - start,
    );
    final chart = (Offset.zero & size).deflate(4);
    final path = Path();
    for (final (index, snapshot) in history.indexed) {
      final elapsed = snapshot.date.millisecondsSinceEpoch - start;
      final x = chart.left + chart.width * elapsed / dateRange;
      final y = high == low
          ? chart.center.dy
          : chart.bottom -
                chart.height * (snapshot.netWorth - low) / (high - low);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawLine(chart.bottomLeft, chart.bottomRight, Paint()..color = grid);
    canvas.drawPath(
      path,
      Paint()
        ..color = line
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_NetWorthChart oldDelegate) =>
      oldDelegate.history != history ||
      oldDelegate.line != line ||
      oldDelegate.grid != grid;
}

/// Exact decimal arithmetic for API-backed VND values.
/// BigInt is used for every money operation; double is used only for chart ratios.
final class _ExactVndAmount {
  const _ExactVndAmount._(this.coefficient, this.scale);

  static final _decimalPattern = RegExp(r'^(0|[1-9]\d*)(?:\.(\d+))?$');

  final BigInt coefficient;
  final int scale;

  factory _ExactVndAmount.fromInt(int value) =>
      _ExactVndAmount._(BigInt.from(value), 0);

  static _ExactVndAmount? tryParse(String value) {
    final match = _decimalPattern.firstMatch(value);
    if (match == null) return null;

    final fraction = match.group(2) ?? '';
    if (fraction.length > 18) return null;

    return _ExactVndAmount._(
      BigInt.parse('${match.group(1)}$fraction'),
      fraction.length,
    );
  }

  static BigInt _pow10(int exponent) => BigInt.from(10).pow(exponent);

  bool get isPositive => coefficient > BigInt.zero;

  double ratioOf(_ExactVndAmount total) {
    if (total.coefficient <= BigInt.zero) return 0;

    final targetScale = scale > total.scale ? scale : total.scale;
    final numerator =
        coefficient * _pow10(targetScale - scale) * BigInt.from(100000000);
    final denominator = total.coefficient * _pow10(targetScale - total.scale);
    if (denominator == BigInt.zero) return 0;

    final scaledRatio = numerator ~/ denominator;
    return scaledRatio.toDouble() / 100000000;
  }

  String formatNumber() {
    final negative = coefficient.isNegative;
    final digits = coefficient.abs().toString().padLeft(scale + 1, '0');
    final integerPart = scale == 0
        ? digits
        : digits.substring(0, digits.length - scale);
    final fractionPart = scale == 0
        ? ''
        : digits
              .substring(digits.length - scale)
              .replaceFirst(RegExp(r'0+$'), '');

    final groupedInteger = integerPart.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    final sign = negative ? '-' : '';
    return '$sign$groupedInteger'
        '${fractionPart.isEmpty ? '' : ',$fractionPart'}';
  }

  String formatVnd() => '${formatNumber()} đ';
}

class _FindPosition extends SearchDelegate<Position?> {
  _FindPosition(this.store) : super(searchFieldLabel: 'Tên, mã, loại tài sản');
  final PortfolioStore store;
  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(
        tooltip: 'Xóa',
        onPressed: () => query = '',
        icon: const Icon(Icons.close),
      ),
  ];
  @override
  Widget buildLeading(BuildContext context) =>
      BackButton(onPressed: () => close(context, null));
  @override
  Widget buildResults(BuildContext context) => buildSuggestions(context);
  @override
  Widget buildSuggestions(BuildContext context) {
    final list = store.positions
        .where(
          (p) => '${p.name} ${p.symbol} ${p.kind.label}'.toLowerCase().contains(
            query.trim().toLowerCase(),
          ),
        )
        .toList();
    if (list.isEmpty) {
      return const Center(child: Text('Không tìm thấy hồ sơ trên thiết bị.'));
    }
    return ListView.builder(
      itemCount: list.length,
      itemBuilder: (context, i) {
        final p = list[i];
        return ListTile(
          leading: Icon(_kindIcon(p.kind)),
          title: Text(p.name),
          subtitle: Text(
            [
              p.kind.label,
              if (p.symbol.isNotEmpty) p.symbol,
              if (p.closed) 'Đã đóng',
              if (!store.balanceHidden)
                PortfolioAmounts.formatVnd(p.marketValue),
            ].join(' · '),
          ),
          onTap: () => close(context, p),
        );
      },
    );
  }
}
