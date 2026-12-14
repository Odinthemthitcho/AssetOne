part of 'portfolio_store.dart';

const _invalidBackup = PortfolioException(
  'Bản sao lưu không hợp lệ hoặc không tương thích. Sổ trên máy được giữ nguyên.',
);

_PortfolioState _decodeBackup(Map<String, dynamic> input) {
  try {
    final s = _PortfolioState.fromJson(input);
    if (s.isDemo ||
        s.nextSequence < 1 ||
        s.nextSequence >= PortfolioAmounts.maxVnd) {
      throw _invalidBackup;
    }
    final sequences = <int>{};
    void checkId(String id, String prefix) {
      if (!id.startsWith('$prefix-')) throw _invalidBackup;
      final n = int.parse(id.substring(prefix.length + 1));
      if (n < 1 ||
          n >= s.nextSequence ||
          !sequences.add(n) ||
          id != '$prefix-$n') {
        throw _invalidBackup;
      }
    }

    for (final a in s.accounts) {
      checkId(a.id, 'account');
      if (a.name.trim().isEmpty) throw _invalidBackup;
    }
    if (s.accounts.isNotEmpty &&
        s.accounts.where((a) => a.primary).length != 1) {
      throw _invalidBackup;
    }
    for (final p in s.positions) {
      checkId(p.id, 'position');
      if (p.accountId != null) s.requireAccount(p.accountId!);
      PortfolioStore._money(p.cost, 'Giá vốn');
      PortfolioStore._money(p.marketValue, 'Định giá');
      final q = PortfolioAmounts.parseDecimal(p.quantity);
      if (q == null ||
          q.startsWith('-') ||
          p.name.trim().isEmpty ||
          (p.kind == AssetKind.debt && p.marketValue > p.cost)) {
        throw _invalidBackup;
      }
      PortfolioStore._validateDueDate(p.details);
    }
    for (final e in s.entries) {
      checkId(e.id, 'entry');
      PortfolioStore._money(e.amount, 'Số tiền');
      if (e.accountId != null) s.requireAccount(e.accountId!);
      if (e.type == EntryKind.transfer) {
        if (e.targetAccountId == null ||
            e.targetAccountId == e.accountId ||
            e.accountId == null) {
          throw _invalidBackup;
        }
        s.requireAccount(e.targetAccountId!);
      } else if (e.targetAccountId != null) {
        throw _invalidBackup;
      }
      final delta = switch (e.type) {
        EntryKind.openingCash ||
        EntryKind.deposit ||
        EntryKind.receivableCollection ||
        EntryKind.income => e.amount,
        EntryKind.withdrawal || EntryKind.expense => -e.amount,
        EntryKind.sale ||
        EntryKind.redemption => e.accountId == null ? 0 : e.amount,
        EntryKind.purchase ||
        EntryKind.debtPayment => e.accountId == null ? 0 : -e.amount,
        _ => 0,
      };
      if (delta != e.cashDelta || (delta != 0 && e.accountId == null)) {
        throw _invalidBackup;
      }
    }
    for (final b in s.budgets.values) {
      PortfolioStore._money(b, 'Ngân sách');
    }
    for (final goal in s.savingsGoals.values) {
      PortfolioStore._money(goal, 'Mục tiêu tiết kiệm');
    }
    final totals = s.totals(verifyCashHistory: true);
    if (s.history.isNotEmpty &&
        (s.history.last.assets != totals.assets ||
            s.history.last.debts != totals.debts)) {
      throw _invalidBackup;
    }
    return s;
  } catch (_) {
    throw _invalidBackup;
  }
}

extension PortfolioBackup on PortfolioStore {
  // Local observation caches and device-only file handles are not transferable.
  Map<String, dynamic> backupDocument() {
    if (_profileId == null || isDemo || busy) {
      throw const PortfolioException('Hãy chờ ghi sổ xong trước khi sao lưu.');
    }
    final data = jsonDecode(_state.encode()) as Map<String, dynamic>;
    data.remove('marketHistory');
    for (final p in data['positions'] as List) {
      (p['details'] as Map).remove('attachmentUri');
    }
    _decodeBackup(data);
    return data;
  }

  Object get revisionToken => _state;
  void validateBackup(Map<String, dynamic> input) {
    _decodeBackup(input);
  }

  Future<void> restoreDocument(
    Map<String, dynamic> input, {
    required Object expected,
  }) {
    final profile = _profileId;
    final epoch = _epoch;
    final next = _decodeBackup(input);
    if (profile == null || isDemo) throw _invalidBackup;
    return _schedule(epoch, () async {
      if (epoch != _epoch || !identical(expected, _state)) {
        throw const PortfolioException(
          'Sổ trên máy vừa thay đổi. Hãy kiểm tra lại.',
        );
      }
      final key = PortfolioStore._storageKey(profile);
      await _storage.write('previous-$key', _state.encode());
      if (epoch != _epoch) throw _invalidBackup;
      next.balanceHidden = next.balanceHidden || _state.balanceHidden;
      next.autoMarket = _state.autoMarket;
      await _storage.write(key, next.encode());
      if (epoch == _epoch) _state = next;
    });
  }

  Future<Map<String, dynamic>?> previousDocument() async {
    final profile = _profileId;
    if (profile == null || isDemo) return null;
    final raw = await _storage.read(
      'previous-${PortfolioStore._storageKey(profile)}',
    );
    if (profile != _profileId || raw == null) return null;
    return jsonDecode(raw) as Map<String, dynamic>;
  }
}
