import 'package:flutter/material.dart';
import '../../../portfolio/domain/month_plan.dart';

import '../../../../core/network/api_client.dart';
import '../../../verification/verification_page.dart';
import '../../../portfolio/data/portfolio_store.dart';
import '../../../portfolio/domain/portfolio_models.dart';
import '../../../portfolio/presentation/asset_catalog.dart';
import '../../../portfolio/presentation/catalog_selector.dart';
import '../../../portfolio/presentation/portfolio_inputs.dart';

enum CashAction {
  create('Thêm tài khoản', Icons.add_card),
  expense('Ghi chi', Icons.north_east),
  income('Ghi thu', Icons.south_west),
  deposit('Nạp tiền', Icons.south_west),
  withdraw('Rút tiền', Icons.north_east),
  transfer('Chuyển tiền', Icons.swap_horiz);

  const CashAction(this.label, this.icon);
  final String label;
  final IconData icon;
}

class CashAccountsPage extends StatefulWidget {
  const CashAccountsPage({
    required this.store,
    this.startCreating = false,
    this.verificationApi,
    super.key,
  });
  final PortfolioStore store;
  final bool startCreating;
  final ApiClient? verificationApi;

  @override
  State<CashAccountsPage> createState() => _CashAccountsPageState();
}

class _CashAccountsPageState extends State<CashAccountsPage> {
  PortfolioStore get _store => widget.store;

  @override
  void initState() {
    super.initState();
    if (widget.startCreating) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _show(CashAction.create);
      });
    }
  }

  Future<void> _show(CashAction action, {String? accountId}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) =>
            _CashForm(store: _store, action: action, accountId: accountId),
      ),
    );
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã lưu.')));
    }
  }

  void _openAccount(CashAccount account) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(
              account.name,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(account.type),
          ),
          ListTile(
            leading: const Icon(Icons.verified_user_outlined),
            title: const Text('Xác minh tài khoản'),
            onTap: () {
              Navigator.pop(sheetContext);
              Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => AssetVerificationPage(
                    api: widget.verificationApi,
                    asset: cashVerification(account),
                  ),
                ),
              );
            },
          ),
          for (final action in [
            CashAction.expense,
            CashAction.income,
            CashAction.deposit,
            CashAction.withdraw,
            CashAction.transfer,
          ])
            ListTile(
              leading: Icon(action.icon),
              title: Text(action.label),
              enabled:
                  action != CashAction.transfer || _store.accounts.length > 1,
              onTap: () {
                Navigator.pop(sheetContext);
                _show(action, accountId: account.id);
              },
            ),
          if (!account.primary)
            ListTile(
              leading: const Icon(Icons.star_outline),
              title: const Text('Đặt làm tài khoản chính'),
              onTap: () async {
                Navigator.pop(sheetContext);
                try {
                  await _store.setPrimary(account.id);
                } catch (_) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Không thể đổi tài khoản chính.'),
                      ),
                    );
                  }
                }
              },
            ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Tài khoản'),
      actions: [
        IconButton(
          tooltip: 'Liên kết ngân hàng',
          icon: const Icon(Icons.link),
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  BankingConnectionPage(api: widget.verificationApi),
            ),
          ),
        ),
      ],
    ),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListenableBuilder(
          listenable: _store,
          builder: (context, _) {
            final accounts = _store.accounts;
            final cash = _store.totals.cash;
            String money(int value) => _store.balanceHidden
                ? '••••••'
                : PortfolioAmounts.formatVnd(value);
            final byType = <String, int>{};
            for (final account in accounts) {
              byType.update(
                account.type,
                (total) => total + account.balance,
                ifAbsent: () => account.balance,
              );
            }
            final now = DateTime.now();
            final month = _store.activity.where(
              (e) =>
                  e.type != EntryKind.openingCash &&
                  e.date.year == now.year &&
                  e.date.month == now.month,
            );
            final inflow = month
                .where((e) => e.cashDelta > 0)
                .fold(0, (sum, e) => sum + e.cashDelta);
            final outflow = month
                .where((e) => e.cashDelta < 0)
                .fold(0, (sum, e) => sum - e.cashDelta);
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 26),
              children: [
                Text(
                  'TỔNG SỐ DƯ',
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.3,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 7),
                Text(
                  money(cash),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final action in CashAction.values)
                      ActionChip(
                        label: Text(action.label),
                        avatar: Icon(action.icon, size: 18),
                        onPressed: switch (action) {
                          CashAction.create => () => _show(action),
                          CashAction.transfer when accounts.length < 2 => null,
                          _ when accounts.isEmpty => null,
                          _ => () => _show(action),
                        },
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                _section(context, 'Tài khoản của tôi'),
                if (accounts.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Thêm tài khoản đầu tiên để theo dõi số dư.'),
                    ),
                  ),
                for (final account in accounts)
                  Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.all(14),
                      onTap: () => _openAccount(account),
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(
                          context,
                        ).colorScheme.surfaceContainerHighest,
                        foregroundColor: Theme.of(context).colorScheme.primary,
                        child: Icon(
                          account.type == 'Tiền mặt'
                              ? Icons.wallet_outlined
                              : Icons.account_balance_outlined,
                        ),
                      ),
                      title: Row(
                        children: [
                          Expanded(
                            child: Text(
                              account.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (account.primary)
                            Icon(
                              Icons.star_rounded,
                              color: Theme.of(context).colorScheme.primary,
                              size: 18,
                            ),
                        ],
                      ),
                      subtitle: Text(
                        [
                          account.type,
                          if (account.institution.isNotEmpty)
                            account.institution,
                        ].join(' · '),
                      ),
                      trailing: Text(
                        money(account.balance),
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                if (accounts.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  _section(context, 'Phân bổ số dư'),
                  Card(
                    child: Column(
                      children: [
                        for (final item in byType.entries)
                          ListTile(
                            title: Text(item.key),
                            trailing: Text(money(item.value)),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                _section(context, 'Dòng tiền tháng này'),
                Card(
                  child: Column(
                    children: [
                      for (final line in [
                        ('Tiền vào', inflow),
                        ('Tiền ra', outflow),
                        ('Dòng tiền ròng', inflow - outflow),
                      ])
                        ListTile(
                          minTileHeight: 43,
                          title: Text(line.$1),
                          trailing: Text(money(line.$2)),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _section(context, 'Giao dịch gần đây'),
                for (final entry
                    in _store.activity
                        .where(
                          (entry) =>
                              entry.accountId != null ||
                              entry.targetAccountId != null,
                        )
                        .take(6))
                  ListTile(
                    title: Text(entry.title),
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
            );
          },
        ),
      ),
    ),
  );

  Widget _section(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      title,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

Future<void> openCashAction(
  BuildContext context,
  PortfolioStore store,
  CashAction action, {
  LedgerEntry? previous,
}) async {
  Future<bool?> show(CashAction op) => Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => _CashForm(store: store, action: op, previous: previous),
    ),
  );
  if (action != CashAction.create && store.accounts.isEmpty) {
    if (await show(CashAction.create) != true || !context.mounted) return;
  }
  if (await show(action) == true && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Đã lưu · ${action.label}')));
  }
}

class _CashForm extends StatefulWidget {
  const _CashForm({
    required this.store,
    required this.action,
    this.accountId,
    this.previous,
  });
  final LedgerEntry? previous;
  final PortfolioStore store;
  final CashAction action;
  final String? accountId;

  @override
  State<_CashForm> createState() => _CashFormState();
}

class _CashFormState extends State<_CashForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _institution = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  late String _category = widget.action == CashAction.income
      ? incomeCategories.first
      : expenseCategories.first;
  String _type = 'Tiền mặt';
  String? _account;
  String? _target;
  bool _primary = false;
  bool _customName = false;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _account =
        widget.accountId ??
        widget.store.accounts.where((a) => a.primary).firstOrNull?.id ??
        widget.store.accounts.firstOrNull?.id;
    _name.text = _type;
    final e = widget.previous;
    if (e != null) {
      _amount.text = e.amount.toString();
      _note.text = e.note;
      _category = e.category;
      _date = e.date;
      _account = e.accountId;
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _institution, _amount, _note]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_key.currentState!.validate()) return;
    final amount = PortfolioAmounts.parseVnd(_amount.text) ?? 0;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      switch (widget.action) {
        case CashAction.create:
          await widget.store.createAccount(
            name: _name.text,
            institution: _institution.text,
            type: _type,
            openingBalance: amount,
            date: _date,
            primary: _primary,
          );
        case CashAction.expense || CashAction.income:
          await widget.store.recordPersonal(
            previous: widget.previous,
            accountId: _account!,
            income: widget.action == CashAction.income,
            category: _category,
            amount: amount,
            date: _date,
            note: _note.text,
          );
        case CashAction.deposit || CashAction.withdraw:
          await widget.store.addCash(
            accountId: _account!,
            amount: amount,
            deposit: widget.action == CashAction.deposit,
            note: _note.text,
            date: _date,
          );
        case CashAction.transfer:
          await widget.store.transfer(
            fromId: _account!,
            toId: _target!,
            amount: amount,
            note: _note.text,
            date: _date,
          );
      }
      if (mounted) Navigator.pop(context, true);
    } on PortfolioException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Không thể lưu dữ liệu. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final create = widget.action == CashAction.create;
    final transfer = widget.action == CashAction.transfer;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.previous == null ? widget.action.label : 'Sửa giao dịch',
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(20, 6, 20, 12),
        child: FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Đang lưu…' : 'Lưu'),
        ),
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: _key,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                PortfolioSection(
                  title: create ? 'Thông tin tài khoản' : 'Tài khoản giao dịch',
                  icon: Icons.account_balance_wallet_outlined,
                  children: [
                    if (create) ...[
                      DropdownButtonFormField<String>(
                        initialValue: _type,
                        decoration: const InputDecoration(
                          labelText: 'Loại tài khoản',
                        ),
                        items: [
                          for (final type in [
                            'Tiền mặt',
                            'Ngân hàng',
                            'Ví điện tử',
                            'Chứng khoán',
                            'Khác',
                          ])
                            DropdownMenuItem(value: type, child: Text(type)),
                        ],
                        onChanged: (value) => setState(() {
                          _type = value!;
                          _institution.clear();
                          _customName = false;
                          _name.text = _type;
                        }),
                      ),
                      const SizedBox(height: 12),
                      if (_type != 'Tiền mặt')
                        CatalogSelector(
                          label: 'Ngân hàng / nhà cung cấp',
                          options: accountInstitutions(_type),
                          value: _institution.text,
                          required: _type != 'Khác',
                          onChanged: (value) => setState(() {
                            _institution.text = value;
                            if (!_customName) {
                              _name.text = value.isEmpty ? _type : value;
                            }
                          }),
                        ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Đặt tên riêng (tùy chọn)'),
                        value: _customName,
                        onChanged: (value) => setState(() {
                          _customName = value;
                          if (!value) {
                            _name.text = _institution.text.isEmpty
                                ? _type
                                : _institution.text;
                          }
                        }),
                      ),
                      if (_customName)
                        TextFormField(
                          controller: _name,
                          maxLength: 80,
                          decoration: const InputDecoration(
                            labelText: 'Tên tài khoản',
                          ),
                          validator: (value) => (value ?? '').trim().isEmpty
                              ? 'Nhập tên tài khoản.'
                              : null,
                        )
                      else
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Tên tài khoản tự động'),
                          subtitle: Text(_name.text),
                        ),
                    ] else ...[
                      _accountField(
                        label: transfer ? 'Từ tài khoản' : 'Tài khoản',
                        value: _account,
                        onChanged: (value) => setState(() {
                          _account = value;
                          if (_target == value) _target = null;
                        }),
                      ),
                      if (transfer) ...[
                        const SizedBox(height: 12),
                        _accountField(
                          label: 'Đến tài khoản',
                          value: _target,
                          excluded: _account,
                          onChanged: (value) => setState(() => _target = value),
                        ),
                      ],
                    ],
                  ],
                ),
                PortfolioSection(
                  title: create ? 'Số dư ghi nhận' : 'Số tiền giao dịch',
                  icon: Icons.payments_outlined,
                  description: create
                      ? 'Số dư thủ công, không tự đọc số dư ngân hàng. Dùng chức năng liên kết ngân hàng riêng nếu có hỗ trợ.'
                      : (widget.action == CashAction.deposit ||
                            widget.action == CashAction.withdraw)
                      ? 'Nạp và rút chỉ điều chỉnh số dư. Dùng Ghi thu hoặc Ghi chi để tính vào ngân sách.'
                      : 'Số tiền thực tế của lần giao dịch này.',
                  children: [
                    if (widget.action == CashAction.income ||
                        widget.action == CashAction.expense)
                      DropdownButtonFormField<String>(
                        initialValue: _category,
                        decoration: const InputDecoration(
                          labelText: 'Nhóm thu chi',
                        ),
                        items: [
                          for (final c
                              in widget.action == CashAction.income
                                  ? incomeCategories
                                  : expenseCategories)
                            DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: (v) => setState(() => _category = v!),
                      ),
                    const SizedBox(height: 12),
                    PortfolioDateInput(
                      label: 'Ngày ghi nhận',
                      required: true,
                      value: _date,
                      onChanged: (v) => setState(() => _date = v!),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _amount,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: create ? 'Số dư ban đầu' : 'Số tiền',
                        suffixText: '₫',
                      ),
                      validator: (value) {
                        if (create && value!.trim().isEmpty) return null;
                        final amount = PortfolioAmounts.parseVnd(value ?? '');
                        return amount == null || amount < (create ? 0 : 1)
                            ? 'Nhập số tiền VND hợp lệ.'
                            : null;
                      },
                    ),
                  ],
                ),
                PortfolioSection(
                  title: create ? 'Thiết lập tài khoản' : 'Ghi chú giao dịch',
                  icon: Icons.settings_outlined,
                  children: [
                    const SizedBox(height: 12),
                    if (create)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Tài khoản chính'),
                        value: _primary,
                        onChanged: (value) => setState(() => _primary = value),
                      )
                    else
                      TextFormField(
                        controller: _note,
                        maxLength: 180,
                        decoration: const InputDecoration(labelText: 'Ghi chú'),
                      ),
                  ],
                ),
                if (_error case final error?)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _accountField({
    required String label,
    required String? value,
    required ValueChanged<String?> onChanged,
    String? excluded,
  }) => DropdownButtonFormField<String>(
    key: ValueKey((label, value, excluded)),
    initialValue: value,
    isExpanded: true,
    decoration: InputDecoration(labelText: label),
    items: [
      for (final account in widget.store.accounts)
        if (account.id != excluded)
          DropdownMenuItem(
            value: account.id,
            child: Text(account.name, overflow: TextOverflow.ellipsis),
          ),
    ],
    onChanged: onChanged,
    validator: (value) => value == null ? 'Chọn tài khoản.' : null,
  );
}
