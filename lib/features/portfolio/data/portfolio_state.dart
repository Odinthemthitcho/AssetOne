part of 'portfolio_store.dart';

final class _PortfolioState {
  _PortfolioState({
    this.nextSequence = 1,
    this.isDemo = false,
    this.balanceHidden = false,
    this.autoMarket = true,
    Map<String, int>? budgets,
    Map<String, int>? savingsGoals,
    List<Position>? positions,
    List<CashAccount>? accounts,
    List<LedgerEntry>? entries,
    List<PortfolioSnapshot>? history,
    Set<String>? dismissedReminders,
    Map<String, List<MarketObservation>>? marketHistory,
  }) : budgets = budgets ?? {},
       savingsGoals = savingsGoals ?? {},
       positions = positions ?? [],
       accounts = accounts ?? [],
       entries = entries ?? [],
       history = history ?? [],
       dismissedReminders = dismissedReminders ?? {},
       marketHistory = marketHistory ?? {};

  int nextSequence;
  final bool isDemo;
  bool balanceHidden;
  bool autoMarket;
  final Map<String, int> budgets;
  final Map<String, int> savingsGoals;
  final List<Position> positions;
  final List<CashAccount> accounts;
  final List<LedgerEntry> entries;
  final List<PortfolioSnapshot> history;
  final Set<String> dismissedReminders;
  final Map<String, List<MarketObservation>> marketHistory;

  void rememberQuote(MarketQuote quote) {
    final key = '${quote.kind.name}:${quote.symbol}';
    final point = MarketObservation.quote(quote);
    final points = marketHistory[key] ?? <MarketObservation>[];
    if (points.any(
      (p) =>
          p.date == point.date &&
          p.price == point.price &&
          p.source == point.source,
    )) {
      return;
    }
    marketHistory[key] = observationsInRange(
      [...points, point],
      90,
      DateTime.now(),
    );
    if (marketHistory[key]!.length > 500) {
      marketHistory[key] = marketHistory[key]!.sublist(
        marketHistory[key]!.length - 500,
      );
    }
    if (marketHistory.length > 100) {
      marketHistory.remove(marketHistory.keys.first);
    }
  }

  _PortfolioState copy() => _PortfolioState(
    nextSequence: nextSequence,
    isDemo: isDemo,
    balanceHidden: balanceHidden,
    autoMarket: autoMarket,
    budgets: Map.of(budgets),
    savingsGoals: Map.of(savingsGoals),
    positions: List.of(positions),
    accounts: List.of(accounts),
    entries: List.of(entries),
    history: List.of(history),
    dismissedReminders: Set.of(dismissedReminders),
    marketHistory: marketHistory.map(
      (key, value) => MapEntry(key, List.of(value)),
    ),
  );

  factory _PortfolioState.fromJson(Map<String, dynamic> source) {
    if (source['version'] != 1) {
      throw const PortfolioException(
        'Phiên bản dữ liệu danh mục chưa được hỗ trợ.',
      );
    }
    List<T> readList<T>(String key, T Function(Map<String, dynamic>) read) =>
        (source[key] as List).cast<Map<String, dynamic>>().map(read).toList();
    final quotes = <String, List<MarketObservation>>{};
    final rawQuotes = source['marketHistory'];
    if (rawQuotes is Map) {
      for (final item in rawQuotes.entries) {
        if (item.key is! String || item.value is! List) continue;
        final list = <MarketObservation>[];
        for (final row in item.value as List) {
          if (row is! Map) continue;
          final point = MarketObservation.read(
            row,
            row['source']?.toString() ?? '',
          );
          if (point != null) list.add(point);
        }
        quotes[item.key as String] = observationsInRange(
          list,
          90,
          DateTime.now(),
        );
      }
    }
    return _PortfolioState(
      marketHistory: quotes,
      nextSequence: source['nextSequence'] as int,
      isDemo: source['isDemo'] as bool? ?? false,
      balanceHidden: source['balanceHidden'] as bool,
      autoMarket: source['autoMarket'] as bool? ?? true,
      budgets: Map<String, int>.from(source['budgets'] as Map? ?? {}),
      savingsGoals: Map<String, int>.from(source['savingsGoals'] as Map? ?? {}),
      positions: readList('positions', Position.fromJson),
      accounts: readList('accounts', CashAccount.fromJson),
      entries: readList('entries', LedgerEntry.fromJson),
      history: readList('history', PortfolioSnapshot.fromJson),
      dismissedReminders: (source['dismissedReminders'] as List)
          .cast<String>()
          .toSet(),
    );
  }

  String encode() => jsonEncode({
    'version': 1,
    'nextSequence': nextSequence,
    'isDemo': isDemo,
    'balanceHidden': balanceHidden,
    'autoMarket': autoMarket,
    'budgets': budgets,
    'savingsGoals': savingsGoals,
    'positions': positions,
    'accounts': accounts,
    'entries': entries,
    'history': history,
    'marketHistory': marketHistory.map(
      (key, value) => MapEntry(key, value.map((p) => p.toJson()).toList()),
    ),
    'dismissedReminders': dismissedReminders.toList(),
  });

  String nextId(String kind) => '$kind-${nextSequence++}';

  void append(
    EntryKind kind,
    String title,
    int amount,
    DateTime date, {
    int cashDelta = 0,
    String? positionId,
    String? accountId,
    String? targetAccountId,
    String note = '',
    String category = '',
    String? quantity,
    String? unitPrice,
    int fee = 0,
    int principal = 0,
    int interest = 0,
    int? realizedProfit,
  }) => entries.add(
    LedgerEntry(
      id: nextId('entry'),
      type: kind,
      title: title,
      amount: amount,
      date: date,
      cashDelta: cashDelta,
      positionId: positionId,
      accountId: accountId,
      targetAccountId: targetAccountId,
      note: note,
      category: category,
      quantity: quantity,
      unitPrice: unitPrice,
      fee: fee,
      principal: principal,
      interest: interest,
      realizedProfit: realizedProfit,
    ),
  );

  List<LedgerEntry> recentActivity() {
    return List.unmodifiable(_chronologicalEntries().reversed);
  }

  Position requirePosition(String id) =>
      positions.where((position) => position.id == id).firstOrNull ??
      (throw const PortfolioException('Không tìm thấy hồ sơ trong danh mục.'));

  void replacePosition(Position newPosition) =>
      positions[positions.indexWhere(
            (position) => position.id == newPosition.id,
          )] =
          newPosition;

  CashAccount requireAccount(String id) =>
      accounts.where((account) => account.id == id).firstOrNull ??
      (throw const PortfolioException('Không tìm thấy tài khoản.'));

  void makePrimary(String id) {
    for (var i = 0; i < accounts.length; i++) {
      final account = accounts[i];
      accounts[i] = account.withStatus(primary: account.id == id);
    }
  }

  void requireFunds(String accountId, int amount) {
    if ((_balances()[accountId] ?? 0) < amount) {
      throw const PortfolioException('Số dư tài khoản không đủ.');
    }
  }

  List<CashAccount> accountsWithBalances() {
    final balances = _balances();
    return List.unmodifiable(
      accounts.map(
        (account) => account.withStatus(balance: balances[account.id] ?? 0),
      ),
    );
  }

  Map<String, int> _balances({bool verifyHistory = false}) {
    final balances = <String, int>{};
    void adjust(String? id, int delta) {
      if (id == null || delta == 0) return;
      final previous = balances[id] ?? 0;
      final balance = previous + delta;
      if (verifyHistory && balance < 0) {
        throw const PortfolioException(
          'Tài khoản không đủ số dư vào ngày giao dịch đã chọn.',
        );
      }
      if (verifyHistory && balance > PortfolioAmounts.maxVnd) {
        throw const PortfolioException(
          'Số dư tài khoản vượt giới hạn ghi nhận.',
        );
      }
      balances[id] = balance;
    }

    for (final entry in _chronologicalEntries()) {
      if (entry.type == EntryKind.transfer) {
        adjust(entry.accountId, -entry.amount);
        adjust(entry.targetAccountId, entry.amount);
      } else {
        adjust(entry.accountId, entry.cashDelta);
      }
    }
    return balances;
  }

  List<LedgerEntry> _chronologicalEntries() => List.of(entries)
    ..sort((a, b) {
      final order = _calendarDay(a.date).compareTo(_calendarDay(b.date));
      return order != 0
          ? order
          : _entrySequence(a).compareTo(_entrySequence(b));
    });

  PortfolioTotals totals({bool verifyCashHistory = false}) {
    final byKind = <AssetKind, int>{};
    var cost = 0;
    var assets = 0;
    var cash = 0;
    for (final balance in _balances(verifyHistory: verifyCashHistory).values) {
      cash = _total(cash, balance);
    }
    for (final position in positions) {
      final kind = position.kind;
      final value = position.marketValue;
      byKind.update(
        kind,
        (previous) => _total(previous, value),
        ifAbsent: () => value,
      );
      if (kind == AssetKind.debt) continue;
      cost = _total(cost, position.cost);
      assets = _total(assets, value);
    }
    return PortfolioTotals(
      cash: cash,
      assets: _total(assets, cash),
      debts: byKind[AssetKind.debt] ?? 0,
      investedCost: cost,
      byKind: byKind,
    );
  }

  void recordSnapshot({bool verifyCashHistory = false}) {
    final total = totals(verifyCashHistory: verifyCashHistory);
    if (history.isEmpty && entries.isEmpty) return;
    final today = _calendarDay(DateTime.now());
    final snapshot = PortfolioSnapshot(
      date: today,
      assets: total.assets,
      debts: total.debts,
    );
    if (history.isNotEmpty && history.last.date == today) {
      history[history.length - 1] = snapshot;
    } else {
      history.add(snapshot);
    }
  }

  List<PortfolioReminder> reminders() {
    final items = <PortfolioReminder>[];
    for (final position in positions) {
      if (position.closed) continue;
      final seen = <String>{};
      for (final key in ['dueDate', 'nextPayment', 'maturityDate']) {
        final value = position.details[key] ?? '';
        final date = DateOnly.tryParse(value);
        if (date == null || !seen.add(value)) continue;
        final id = '${position.id}:$value';
        if (dismissedReminders.contains(id)) continue;
        final label = key == 'maturityDate'
            ? 'Đáo hạn · '
            : key == 'nextPayment'
            ? 'Thanh toán · '
            : '';
        items.add(
          PortfolioReminder(
            id: id,
            positionId: position.id,
            kind: position.kind,
            title: '$label${position.name}',
            dueDate: DateTime(date.year, date.month, date.day),
          ),
        );
      }
    }
    items.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return List.unmodifiable(items);
  }

  static DateTime _calendarDay(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static int _entrySequence(LedgerEntry entry) =>
      int.parse(entry.id.substring('entry-'.length));

  static int _total(int running, int amount) {
    final total = running + amount;
    if (total < 0 || total > PortfolioAmounts.maxVnd) {
      throw const PortfolioException(
        'Tổng giá trị danh mục vượt giới hạn ghi nhận.',
      );
    }
    return total;
  }
}
