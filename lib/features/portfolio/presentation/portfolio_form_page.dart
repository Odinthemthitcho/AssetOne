import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/attachments/local_documents.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import 'stock_picker.dart';
import 'asset_catalog.dart';
import 'catalog_selector.dart';
import '../data/portfolio_store.dart';
import '../data/market_valuation.dart';
import '../domain/market_quote.dart';
import '../domain/portfolio_models.dart';
import 'portfolio_fields.dart';
import 'portfolio_inputs.dart';
import 'market_valuation_card.dart';
import 'market_price_preview.dart';
import 'market_history_card.dart';
import 'asset_appraisal_page.dart';
import '../domain/reference_valuation.dart';
import '../domain/market_history.dart';

enum _QuoteIssue {
  sourceNotConfigured(
    'Nguồn báo giá tự động chưa được kết nối. Bạn có thể nhập giá trị hiện tại ở bên dưới.',
  ),
  sessionExpired(
    'Phiên đăng nhập đã hết hạn. Hãy đăng nhập lại để lấy báo giá.',
  ),
  bondNoTrades(
    'HNX chưa công bố giao dịch cho mã này trong 7 ngày gần nhất. Bạn có thể nhập tổng giá trị ở bên dưới.',
  ),
  fundSourceUnavailable(
    'Mã quỹ này chưa có nguồn NAV tự động. Bạn có thể nhập tổng giá trị ở bên dưới.',
  ),
  fundUnavailable(
    'Chưa lấy được NAV công bố cho mã quỹ này. Hãy thử lại hoặc nhập tổng giá trị ở bên dưới.',
  ),
  unavailable('Chưa lấy được giá mới. Hãy thử cập nhật lại.');

  const _QuoteIssue(this.message);
  final String message;
}

class PortfolioFormPage extends StatefulWidget {
  const PortfolioFormPage({
    super.key,
    required this.store,
    required this.kind,
    this.verificationApi,
  });

  final PortfolioStore store;
  final AssetKind kind;
  final ApiClient? verificationApi;

  @override
  State<PortfolioFormPage> createState() => _PortfolioFormPageState();
}

class _PortfolioFormPageState extends State<PortfolioFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _values = <String, String>{};
  final _catalogDetails = <String>{};
  String _selectedCatalogLabel = '';
  MarketQuote? _quote;
  ReferenceValuation? _reference;
  int _referenceVersion = 0;
  static const _referenceFields = [
    'name',
    'brand',
    'modelYear',
    'trim',
    'mileageKm',
    'province',
    'district',
    'ward',
    'street',
    'area',
    'address',
    'propertyType',
  ];
  bool _walletMode = false;
  bool _walletBusy = false;
  int _walletRequest = 0;
  String? _walletError;
  String? _walletCheckedAt;
  String? _walletSource;
  bool get _walletSupported =>
      kind == AssetKind.crypto &&
      [
        'BTC',
        'ETH',
        'BNB',
        'SOL',
        'USDT',
        'USDC',
      ].contains(_value('symbol').toUpperCase());
  String get _walletNetwork => switch (_value('symbol').toUpperCase()) {
    'BTC' => 'Bitcoin mainnet',
    'BNB' => 'BNB Smart Chain mainnet',
    'SOL' => 'Solana mainnet',
    'USDT' || 'USDC' => 'Ethereum mainnet (ERC20)',
    _ => 'Ethereum mainnet',
  };
  void _resetWallet({bool leaveMode = false}) {
    _walletRequest++;
    _walletBusy = false;
    _walletCheckedAt = null;
    _walletSource = null;
    _walletError = null;
    if (_walletMode) _values.remove('quantity');
    if (leaveMode) {
      _walletMode = false;
      _values.remove('walletAddress');
    }
  }

  void _setWalletMode(bool value) => setState(() {
    _resetWallet(leaveMode: !value);
    _walletMode = value;
    _values.remove('quantity');
    if (value) {
      _values['operation'] = 'Đã sở hữu';
      _values['storageType'] = 'Ví cá nhân';
      _values.remove('institution');
      _values.remove('transactionHash');
      _account = null;
    }
  });
  Future<void> _readWallet() async {
    if (_walletBusy || widget.verificationApi == null) return;
    final address = _value('walletAddress');
    final symbol = _value('symbol').toUpperCase();
    final request = ++_walletRequest;
    setState(() {
      _walletBusy = true;
      _walletError = null;
      _walletCheckedAt = null;
      _walletSource = null;
      _values.remove('quantity');
    });
    try {
      final response = await widget.verificationApi!.post(
        '/api/market/wallet-balance',
        body: {'symbol': symbol, 'address': address},
      );
      final data = response['data'];
      if (data is! Map ||
          data['symbol'] != symbol ||
          data['address'] != address ||
          data['network'] != _walletNetwork ||
          data['balance'] is! String ||
          data['source'] is! String ||
          data['checkedAt'] is! String) {
        throw const FormatException('Phản hồi số dư không hợp lệ.');
      }
      final quantity = PortfolioAmounts.parseDecimal(data['balance'] as String);
      final checkedAt = DateTime.tryParse(data['checkedAt'] as String);
      if (quantity == null ||
          quantity.startsWith('-') ||
          checkedAt == null ||
          DateTime.now().difference(checkedAt).abs() >
              const Duration(minutes: 10)) {
        throw const FormatException(
          'Số dư hoặc thời điểm tra cứu không hợp lệ.',
        );
      }
      if (!mounted ||
          request != _walletRequest ||
          !_walletMode ||
          address != _value('walletAddress')) {
        return;
      }
      setState(() {
        _date = DateUtils.dateOnly(DateTime.now());
        _values['quantity'] = quantity;
        _walletSource = data['source'] as String;
        _walletCheckedAt = checkedAt.toIso8601String();
      });
    } catch (e) {
      if (mounted && request == _walletRequest) {
        setState(() => _walletError = 'Không đọc được số dư: $e');
      }
    } finally {
      if (mounted && request == _walletRequest) {
        setState(() => _walletBusy = false);
      }
    }
  }

  Widget _walletPanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_walletSupported)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Đọc số dư từ địa chỉ ví công khai'),
          subtitle: const Text(
            'BTC, ETH, BNB, SOL và USDT/USDC ERC20; không cần mật khẩu ví.',
          ),
          value: _walletMode,
          onChanged: _setWalletMode,
        ),
      if (_walletMode) ...[
        Text(_walletNetwork),
        _text('walletAddress', 'Địa chỉ ví công khai', required: true),
        OutlinedButton.icon(
          onPressed:
              _walletBusy ||
                  widget.verificationApi == null ||
                  _value('walletAddress').isEmpty
              ? null
              : _readWallet,
          icon: const Icon(Icons.sync),
          label: Text(
            _walletBusy ? 'Đang đọc số dư…' : 'Đọc số dư từ blockchain',
          ),
        ),
        if (_walletError != null)
          Text(
            _walletError!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_walletCheckedAt != null) ...[
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.account_balance_wallet_outlined),
            title: Text('${_value('quantity')} $_unit'),
            subtitle: Text(
              'Nguồn: $_walletSource\nĐọc lúc: ${DateTime.parse(_walletCheckedAt!).toLocal()}',
            ),
          ),
          if (_decimal('quantity') == '0')
            const Text(
              'Địa chỉ này có số dư 0. Hiện chưa thể tạo khoản nắm giữ bằng 0.',
            ),
        ],
        const Text(
          'Số dư của một địa chỉ, không phải tổng số dư mọi địa chỉ của ví. Chỉ ghi nhận tại thời điểm đọc, chưa chứng minh quyền sở hữu.',
        ),
      ] else
        const Text(
          'Số dư ghi nhận thủ công; chưa kết nối sàn giao dịch hoặc địa chỉ ví.',
        ),
    ],
  );

  _QuoteIssue? _quoteIssue;
  int _quoteRequest = 0;
  Timer? _symbolQuoteTimer;
  String _historySymbol = '';
  bool _manualQuote = false;
  bool _quoteBusy = false;
  bool _quoteApplied = false;
  int _currentFieldVersion = 0;
  int _goldUnitVersion = 0;
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  String? _account;
  LocalDocument? _document;
  bool _selectingDocument = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _symbolQuoteTimer?.cancel();
    super.dispose();
  }

  AssetKind get kind => widget.kind;
  bool get _lookupTypedSymbol =>
      kind == AssetKind.bond || kind == AssetKind.fund;
  List<PortfolioFieldGroup> get groups => portfolioFields[kind]!;
  bool get _quantified => kind.isQuantityBased;
  String _value(String key) => _values[key]?.trim() ?? '';
  int _money(String key) => PortfolioAmounts.parseVnd(_value(key)) ?? 0;
  String? _decimal(String key) => PortfolioAmounts.parseDecimal(_value(key));
  DateTime? _storedDate(String key) => DateTime.tryParse(_value(key));
  String get _currency => _values['currency'] ?? 'VND';
  String get _operation => _values['operation'] ?? 'Đã sở hữu';
  bool get _newPurchase =>
      !_receivable && (_operation == 'Mua' || _operation == 'Gửi tiền');
  bool get _receivable =>
      kind == AssetKind.other && _value('category') == receivableCategory;
  bool get _usesFinancing => _value('hasDebt') == 'Có';
  bool get _isRealEstate => kind == AssetKind.realEstate;
  bool get _canUseCash =>
      kind != AssetKind.debt &&
      kind != AssetKind.insurance &&
      kind != AssetKind.retirement;
  bool get _canHaveFees =>
      kind != AssetKind.debt &&
      kind != AssetKind.deposit &&
      kind != AssetKind.insurance &&
      kind != AssetKind.retirement;
  bool get _costCanBeZero =>
      kind == AssetKind.insurance ||
      kind == AssetKind.retirement ||
      (!_newPurchase && _quantified);

  String get _unit => kind == AssetKind.metal
      ? _value('unit')
      : (kind.unitLabel.isEmpty
            ? _value('symbol').toUpperCase()
            : kind.unitLabel);

  void _selectDepositTerm(String? term) {
    if (term == null) return;
    final months = int.tryParse(term.split(' ').first);
    if (months == null) return;
    final lastDay = DateTime(_date.year, _date.month + months + 1, 0);
    final day = _date.day < lastDay.day ? _date.day : lastDay.day;
    _values['dueDate'] = dateInputValue(
      DateTime(lastDay.year, lastDay.month, day),
    );
  }

  void _set(String key, String? value) {
    final goldChanged =
        kind == AssetKind.metal &&
        ['metalType', 'institution', 'unit'].contains(key) &&
        _value(key) != value;
    setState(() {
      if (_reference != null &&
          (key == 'current' || _referenceFields.contains(key))) {
        _clearReference(keepPrice: key == 'current');
      }
      if (key == 'walletAddress') _resetWallet();
      if (key == 'symbol') {
        _resetWallet(leaveMode: true);
        _quote = null;
        _quoteApplied = false;
        _quoteIssue = null;
        _quoteRequest++;
        _quoteBusy = false;
        _historySymbol = '';
        if (kind != AssetKind.bond || !_manualQuote) {
          _manualQuote = false;
          _values.remove('current');
          _currentFieldVersion++;
        }
      }
      if (key == 'current') {
        _quoteApplied = false;
        _manualQuote = true;
      }
      if (value == null) {
        _values.remove(key);
      } else {
        _values[key] = value;
      }
      if (goldChanged) {
        if (key == 'unit') {
          _values.remove('quantity');
          _values.remove('unitPrice');
          _goldUnitVersion++;
        }
        _values['symbol'] = goldMarketSymbol(
          _value('metalType'),
          _value('institution'),
          _value('unit'),
        );
        _quote = null;
        _quoteApplied = false;
        _manualQuote = false;
        _quoteIssue = null;
        _quoteRequest++;
        _quoteBusy = false;
        _values.remove('current');
        _currentFieldVersion++;
      }
      if (kind == AssetKind.deposit) {
        if (key == 'term') _selectDepositTerm(value);
        if (key == 'dueDate') _values.remove('term');
      }
      _error = null;
    });
    if (goldChanged && _supportsQuote) {
      _loadQuote();
    }
    if (_lookupTypedSymbol && key == 'symbol') {
      _scheduleSymbolQuote();
    }
  }

  void _scheduleSymbolQuote() {
    _symbolQuoteTimer?.cancel();
    if (!_supportsQuote || widget.verificationApi == null) return;
    _symbolQuoteTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) _refreshQuote();
    });
  }

  void _refreshQuote() {
    _symbolQuoteTimer?.cancel();
    unawaited(_loadQuote());
  }

  int _sourceVnd(String key) {
    if (_currency == 'VND') return _money(key);
    return PortfolioAmounts.product(
      _decimal(key) ?? '0',
      _decimal('conversionRate') ?? '0',
    );
  }

  int get _tradeAmount {
    if (!_quantified) return _sourceVnd('cost');
    final quantity = _decimal('quantity') ?? '0';
    if (_currency == 'VND') {
      return PortfolioAmounts.product(quantity, _money('unitPrice').toString());
    }
    return PortfolioAmounts.product(
      quantity,
      _decimal('unitPrice') ?? '0',
      _decimal('conversionRate') ?? '0',
    );
  }

  int get _cost => _tradeAmount + _money('fee') + _money('tax');

  int _ownedShare(int total) => _isRealEstate
      ? PortfolioAmounts.ownedShare(
          total,
          _decimal('ownershipPercent') ?? '100',
        )
      : total;

  int get _current {
    if (_receivable) return _cost;
    if (_quoteApplied && _quote != null) {
      return _quote!.valueFor(_decimal('quantity') ?? '0');
    }
    if (kind == AssetKind.deposit) return _cost;
    if (kind == AssetKind.insurance) return _money('current');
    return _value('current').isEmpty ? _tradeAmount : _money('current');
  }

  int get _depositInterest {
    final end = _storedDate('dueDate');
    final rate = _decimal('annualRate');
    if (end == null || rate == null) return 0;
    final startDay = DateTime.utc(_date.year, _date.month, _date.day);
    final endDay = DateTime.utc(end.year, end.month, end.day);
    final dayCount = endDay.difference(startDay).inDays;
    if (dayCount <= 0) return 0;
    return PortfolioAmounts.simpleInterest(_cost, rate, dayCount);
  }

  Widget _stockSelector() => FormField<String>(
    validator: (_) =>
        _value('symbol').isEmpty ? 'Vui lòng chọn cổ phiếu' : null,
    builder: (field) => InputDecorator(
      decoration: InputDecoration(
        labelText: 'Cổ phiếu',
        errorText: field.errorText,
      ),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(
          _value('symbol').isEmpty
              ? 'Chọn cổ phiếu'
              : '${_value('symbol')} · ${_value('name')}',
        ),
        subtitle: Text(
          _value('symbol').isEmpty
              ? 'Tìm theo mã hoặc tên công ty'
              : _value('exchange'),
        ),
        trailing: const Icon(Icons.search),
        onTap: () async {
          final choice = await Navigator.push<StockChoice>(
            context,
            MaterialPageRoute(
              builder: (_) => StockPickerPage(api: widget.verificationApi),
            ),
          );
          if (!mounted || choice == null) return;
          setState(() {
            _quote = null;
            _quoteApplied = false;
            _manualQuote = false;
            _quoteIssue = null;
            _quoteRequest++;
            _quoteBusy = false;
            _values.remove('current');
            _currentFieldVersion++;
            _values['symbol'] = choice.symbol;
            _values['name'] = choice.name;
            _values['exchange'] = choice.exchange;
            _error = null;
          });
          field.didChange(choice.symbol);
          _loadQuote();
        },
      ),
    ),
  );

  String get _suggestedName {
    if (_value('name').isNotEmpty) {
      return kind == AssetKind.vehicle && _value('brand').isNotEmpty
          ? '${_value('brand')} ${_value('name')}'
          : _value('name');
    }
    final parts = switch (kind) {
      AssetKind.bond => [_value('issuer'), _value('symbol')],
      AssetKind.realEstate => [_value('propertyType'), _value('address')],
      AssetKind.deposit => [_value('institution'), _value('term')],
      AssetKind.metal => [_value('metalType'), _value('institution')],
      AssetKind.retirement => [_value('retirementType'), _value('institution')],
      AssetKind.insurance => [
        _value('insuranceType'),
        _value('institution'),
        _value('policyNumber'),
      ],
      AssetKind.other => [
        _value('category'),
        _value('domain').isNotEmpty ? _value('domain') : _value('referenceId'),
      ],
      AssetKind.debt => [
        _value('loanType'),
        _value('institution'),
        _value('contractNumber'),
      ],
      _ => [_value('symbol')],
    };
    final name = parts.where((v) => v.isNotEmpty).join(' · ');
    return name.isEmpty ? kind.label : name;
  }

  Widget _assetSelector() {
    final entries = assetCatalog[kind]!;
    String label(AssetCatalogEntry e) => kind == AssetKind.vehicle
        ? '${e.details['brand']} · ${e.name}'
        : e.label;
    return CatalogSelector(
      label: kind.label,
      options: [...entries.map(label), 'Không có trong danh mục'],
      value: _selectedCatalogLabel,
      required: true,
      allowCustom: false,
      onChanged: (choice) {
        setState(() {
          _resetWallet(leaveMode: true);
          _clearReference();
          for (final key in _catalogDetails) {
            _values.remove(key);
          }
          _catalogDetails.clear();
          _values.remove('name');
          _values.remove('symbol');
          if (_quoteApplied) {
            _values.remove('current');
            _currentFieldVersion++;
          }
          _quote = null;
          _quoteApplied = false;
          _manualQuote = false;
          _quoteIssue = null;
          _quoteRequest++;
          _quoteBusy = false;
          _historySymbol = '';
          _selectedCatalogLabel = choice;
          for (final entry in entries) {
            if (label(entry) != choice) continue;
            _values['name'] = entry.name;
            _values['symbol'] = entry.symbol;
            _values.addAll(entry.details);
            _catalogDetails.addAll(entry.details.keys);
            break;
          }
          _error = null;
        });
        if (_supportsQuote) _refreshQuote();
      },
    );
  }

  bool get _supportsQuote => supportsMarketQuote(kind, _value('symbol'));

  bool get _supportsReference =>
      kind == AssetKind.vehicle ||
      (kind == AssetKind.realEstate &&
          const ['Đất nền', 'Nhà phố'].contains(_value('propertyType')));

  void _clearReference({bool keepPrice = false}) {
    if (_reference == null) return;
    _reference = null;
    if (!keepPrice) {
      _values.remove('current');
      _currentFieldVersion++;
    }
  }

  Future<void> _lookUpReference() async {
    final api = widget.verificationApi;
    if (api == null) return;
    final vehicle = kind == AssetKind.vehicle;
    final next = await Navigator.of(context).push<ReferenceValuation>(
      MaterialPageRoute(
        builder: (_) => AssetAppraisalPage(
          api: api,
          kind: kind,
          initial: vehicle
              ? {
                  'brand': _value('brand'),
                  'model': _value('name'),
                  'year': _value('modelYear'),
                  'variant': _value('trim'),
                  'mileage': _value('mileageKm'),
                }
              : {
                  'listingType': _value('propertyType') == 'Nhà phố'
                      ? 'nha'
                      : 'dat',
                  'district': _value('district'),
                  'ward': _value('ward'),
                  'street': _value('street'),
                  'areaM2': _value('area'),
                },
        ),
      ),
    );
    if (!mounted || next == null) return;
    setState(() {
      final identity = next.identity;
      if (vehicle) {
        _values.addAll({
          'brand': identity['brand'] ?? '',
          'name': identity['model'] ?? '',
          'modelYear': identity['year'] ?? '',
          'trim': identity['variant'] ?? '',
          'mileageKm': identity['mileage'] ?? '',
        });
        if (_selectedCatalogLabel.isEmpty) {
          _selectedCatalogLabel = 'Không có trong danh mục';
        }
      } else {
        _values.addAll({
          'province': 'TP.HCM',
          'propertyType': identity['listingType'] == 'nha'
              ? 'Nhà phố'
              : 'Đất nền',
          'district': identity['district'] ?? '',
          'ward': identity['ward'] ?? '',
          'street': identity['street'] ?? '',
          'area': identity['areaM2'] ?? '',
        });
      }
      _reference = next;
      _values['current'] = next.estimate.toString();
      _currentFieldVersion++;
      _referenceVersion++;
    });
  }

  Future<void> _loadQuote() async {
    if (_quoteBusy || widget.verificationApi == null || !_supportsQuote) return;
    final symbol = _value('symbol').toUpperCase();
    final request = ++_quoteRequest;
    setState(() {
      _quoteBusy = true;
      if (_lookupTypedSymbol) _historySymbol = symbol;
      if (_quoteIssue != _QuoteIssue.sourceNotConfigured) _quoteIssue = null;
    });
    try {
      final quote = await fetchMarketQuote(
        widget.verificationApi!,
        kind,
        symbol,
      );
      if (mounted &&
          request == _quoteRequest &&
          symbol == _value('symbol').toUpperCase()) {
        setState(() {
          _quote = quote;
          _quoteIssue = null;
          _quoteApplied = !_manualQuote;
        });
        try {
          await widget.store.recordMarketObservation(quote);
        } catch (_) {
          /* Quote remains visible if local storage fails. */
        }
        if (mounted && request == _quoteRequest) setState(() {});
      }
    } catch (error) {
      if (mounted && request == _quoteRequest) {
        setState(() {
          _quoteIssue = switch (error) {
            ApiException(code: 'market_source_not_configured') =>
              kind == AssetKind.fund
                  ? _QuoteIssue.fundSourceUnavailable
                  : _QuoteIssue.sourceNotConfigured,
            ApiException(code: 'bond_quote_no_trades') =>
              _QuoteIssue.bondNoTrades,
            ApiException(statusCode: 401) => _QuoteIssue.sessionExpired,
            _ when kind == AssetKind.fund => _QuoteIssue.fundUnavailable,
            _ => _QuoteIssue.unavailable,
          };
        });
      }
    } finally {
      if (mounted && request == _quoteRequest) {
        setState(() => _quoteBusy = false);
      }
    }
  }

  String? get _initialPriceVnd {
    if (!_quantified || _operation != 'Mua' || _walletMode) return null;
    if (_currency == 'VND') {
      final price = PortfolioAmounts.parseVnd(_value('unitPrice'));
      return price != null && price > 0 ? price.toString() : null;
    }
    final price = double.tryParse(_decimal('unitPrice') ?? '');
    final rate = double.tryParse(_decimal('conversionRate') ?? '');
    if (price == null ||
        rate == null ||
        !price.isFinite ||
        !rate.isFinite ||
        price <= 0 ||
        rate <= 0) {
      return null;
    }
    final vnd = price * rate;
    if (!vnd.isFinite || vnd > PortfolioAmounts.maxVnd) return null;
    return PortfolioAmounts.parseDecimal(vnd.toStringAsFixed(8));
  }

  Widget _marketHistoryPanel() {
    final symbol = _value('symbol').toUpperCase();
    final price = double.tryParse(_initialPriceVnd ?? '');
    final quantity = _decimal('quantity');
    PurchasePoint? draft;
    double? average;
    if (price != null &&
        price > 0 &&
        quantity != null &&
        (double.tryParse(quantity) ?? 0) > 0) {
      try {
        draft = PurchasePoint(
          date: _date,
          quantity: quantity,
          price: price,
          total: _cost,
          fee: _money('fee') + _money('tax'),
          draft: true,
        );
        average = _cost / double.parse(quantity);
      } on FormatException {
        /* Incomplete form: no draft point. */
      }
    }
    return MarketHistoryCard(
      kind: kind,
      symbol: symbol,
      unit: _unit,
      supported: _supportsQuote,
      api: _lookupTypedSymbol && _historySymbol != symbol
          ? null
          : widget.verificationApi,
      quote: _quote,
      local: widget.store.marketObservations(kind, symbol),
      purchases: purchasesFor(
        widget.store.positions,
        widget.store.activity,
        kind,
        symbol,
      ),
      draft: draft,
      averageCost: average,
      manualValue: !_supportsQuote && _value('current').isNotEmpty
          ? PortfolioAmounts.parseVnd(_value('current'))
          : null,
      demo: widget.store.isDemo,
    );
  }

  Widget _quotePanel() {
    final symbol = _value('symbol').toUpperCase();
    Widget? pricePreview;
    if (_quote == null && _quoteIssue == _QuoteIssue.sourceNotConfigured) {
      if (kind == AssetKind.stock) {
        pricePreview = MarketPricePreview.stock(symbol: symbol);
      } else if (kind == AssetKind.etf &&
          assetCatalog[kind]!.any((entry) => entry.symbol == symbol)) {
        pricePreview = MarketPricePreview.etf(symbol: symbol);
      }
    }
    return MarketValuationCard(
      kind: kind,
      quote: _quote,
      quantity: _decimal('quantity'),
      unit: switch (kind) {
        AssetKind.bond => 'trái phiếu',
        AssetKind.fund => 'CCQ',
        AssetKind.metal => _unit,
        _ => _quote?.symbol ?? _unit,
      },
      applied: _quoteApplied,
      busy: _quoteBusy,
      emptyMessage: _supportsQuote
          ? null
          : switch (kind) {
              AssetKind.bond =>
                'Nhập mã trái phiếu ở phần thông tin để tra giá.',
              AssetKind.fund => 'Chọn quỹ hoặc nhập mã quỹ để tra NAV.',
              _ => null,
            },
      error: pricePreview == null ? _quoteIssue?.message : null,
      pricePreview: pricePreview,
      onRefresh: !_supportsQuote || _quoteBusy || widget.verificationApi == null
          ? null
          : _refreshQuote,
      signedIn: widget.verificationApi != null,
      onToggleMode: _quote == null
          ? null
          : () => setState(() {
              _quoteApplied = !_quoteApplied;
              _manualQuote = !_quoteApplied;
              if (_quoteApplied) {
                _values.remove('current');
                _currentFieldVersion++;
              }
            }),
    );
  }

  Widget _text(
    String key,
    String label, {
    PortfolioFieldType type = PortfolioFieldType.text,
    bool required = false,
    bool positive = false,
    String? suffix,
    String? hint,
  }) {
    return TextFormField(
      key: ValueKey(
        key == 'current'
            ? '$key-$_currentFieldVersion'
            : kind == AssetKind.metal && ['quantity', 'unitPrice'].contains(key)
            ? '$key-$_goldUnitVersion'
            : _referenceFields.contains(key)
            ? '$key-$_referenceVersion'
            : key,
      ),
      initialValue: _values[key],
      keyboardType: portfolioKeyboard(type),
      textInputAction: type == PortfolioFieldType.note
          ? TextInputAction.newline
          : TextInputAction.next,
      minLines: type == PortfolioFieldType.note ? 2 : 1,
      maxLines: type == PortfolioFieldType.note ? 4 : 1,
      textCapitalization: key == 'symbol'
          ? TextCapitalization.characters
          : TextCapitalization.none,
      decoration: InputDecoration(
        labelText: label,
        suffixText: suffix,
        hintText: hint,
      ),
      validator: (text) {
        final error = validatePortfolioText(
          text,
          type,
          required: required,
          positive: positive,
        );
        if (error != null) return error;
        if (key == 'ownershipPercent') {
          if (_decimal(key) case final percent?) {
            final portion = PortfolioDecimal.parse(percent);
            if (!portion.isPositive ||
                portion.compareTo(PortfolioDecimal.parse('100')) > 0) {
              return 'Nhập tỷ lệ lớn hơn 0% và tối đa 100%';
            }
          }
        }
        return null;
      },
      onChanged: (text) => _set(key, text),
    );
  }

  Widget _options(
    String key,
    String label,
    List<String> options, {
    bool required = false,
    bool wrap = false,
    String? initialValue,
  }) {
    final current = _values[key] ?? initialValue;
    if (!wrap) {
      return DropdownButtonFormField<String>(
        key: ValueKey(key),
        initialValue: current,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          for (final option in options)
            DropdownMenuItem(
              value: option,
              child: Text(option, overflow: TextOverflow.ellipsis),
            ),
        ],
        validator: (selected) =>
            required && selected == null ? 'Vui lòng chọn một mục' : null,
        onChanged: (selected) => _set(key, selected),
      );
    }
    return FormField<String>(
      key: ValueKey(key),
      initialValue: current,
      validator: (_) =>
          required && current == null ? 'Vui lòng chọn một mục' : null,
      builder: (field) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodyMedium),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in options)
                ChoiceChip(
                  label: Text(option),
                  selected: current == option,
                  onSelected: (selected) {
                    final next = selected
                        ? option
                        : (required ? current : null);
                    field.didChange(next);
                    _set(key, next);
                  },
                ),
            ],
          ),
          if (field.errorText case final message?)
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
        ],
      ),
    );
  }

  Widget _extra(PortfolioField spec) {
    if (_catalogDetails.contains(spec.key)) {
      return ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(spec.label),
        subtitle: Text(_value(spec.key)),
        trailing: const Icon(Icons.lock_outline, size: 18),
      );
    }
    final catalog = catalogFieldOptions(kind, spec.key);
    if (catalog.isNotEmpty) {
      return CatalogSelector(
        key: ValueKey(spec.key),
        label: spec.label,
        options: catalog,
        value: _value(spec.key),
        required: spec.required,
        allowCustom: spec.key != 'modelYear',
        onChanged: (value) => _set(spec.key, value.isEmpty ? null : value),
      );
    }
    return switch (spec.type) {
      PortfolioFieldType.date => PortfolioDateInput(
        key: ValueKey(spec.key),
        label: spec.label,
        required: spec.required,
        value: _storedDate(spec.key),
        onChanged: (date) =>
            _set(spec.key, date == null ? null : dateInputValue(date)),
      ),
      PortfolioFieldType.choice || PortfolioFieldType.chips => _options(
        spec.key,
        spec.label,
        spec.choices,
        required: spec.required,
        wrap: spec.type == PortfolioFieldType.chips,
      ),
      PortfolioFieldType.toggle => SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(spec.label),
        value: _value(spec.key) == 'Có',
        onChanged: (enabled) => _set(spec.key, enabled ? 'Có' : null),
      ),
      _ => _text(
        spec.key,
        spec.label,
        type: spec.type,
        required: spec.required,
        suffix: spec.type == PortfolioFieldType.money ? '₫' : null,
        hint: spec.key == 'ownershipPercent' ? '100% nếu bỏ trống' : null,
      ),
    };
  }

  List<String> get _operations => [
    'Đã sở hữu',
    if (kind == AssetKind.deposit) 'Gửi tiền' else if (_canUseCash) 'Mua',
    if (kind == AssetKind.foreignCurrency) 'Nhận',
    if (kind == AssetKind.crypto || kind == AssetKind.foreignCurrency)
      'Chuyển vào',
    if (kind == AssetKind.crypto) ...['Airdrop', 'Staking Reward'],
  ];

  String? _dateError() {
    if (_date.isAfter(DateUtils.dateOnly(DateTime.now()))) {
      return '${kind.startLabel} phải là hôm nay hoặc một ngày trước đó.';
    }
    final issueDate = _storedDate('issueDate');
    if (issueDate != null && issueDate.isAfter(_date)) {
      return 'Ngày phát hành phải trước hoặc trùng ngày giao dịch.';
    }
    for (final key in [
      if (kind == AssetKind.deposit || kind == AssetKind.bond) 'dueDate',
      'maturityDate',
      'firstPayment',
      'nextPayment',
    ]) {
      final date = _storedDate(key);
      if (date != null && !date.isAfter(_date)) {
        final label = groups
            .expand((group) => group.fields)
            .firstWhere((field) => field.key == key)
            .label;
        return '$label phải sau ${kind.startLabel.toLowerCase()}.';
      }
    }
    if (kind == AssetKind.insurance &&
        (_storedDate('birthDate')?.isAfter(_date) ?? false)) {
      return 'Ngày sinh phải trước hoặc trùng ngày hiệu lực.';
    }
    return null;
  }

  Map<String, String> _details() {
    final values = <String, String>{};
    for (final spec in groups.expand((group) => group.fields)) {
      final raw = _value(spec.key);
      if (!spec.isVisible(_values) || raw.isEmpty) continue;
      values[spec.key] = switch (spec.type) {
        PortfolioFieldType.money => _money(spec.key).toString(),
        PortfolioFieldType.decimal => _decimal(spec.key)!,
        _ => raw,
      };
    }
    if (values['dueDate'] == null) {
      if (values['maturityDate'] case final maturity?) {
        values['dueDate'] = maturity;
      }
    }
    if (_value('note').isNotEmpty) values['note'] = _value('note');
    if (_walletMode) {
      values.addAll({
        'balanceMode': 'address_snapshot',
        'walletAddress': _value('walletAddress'),
        'balanceSource': _walletSource!,
        'balanceCheckedAt': _walletCheckedAt!,
        'network': _walletNetwork,
        'storageType': 'Ví cá nhân',
      });
    }
    if (_quoteApplied && _quote != null) {
      if (!isQuoteFresh(kind, _quote!.observedAt, DateTime.now())) {
        throw const FormatException(
          'Báo giá đã quá hạn. Hãy lấy lại giá hoặc nhập thủ công.',
        );
      }
      values.addAll(_quote!.metadata);
    } else if (_value('current').isNotEmpty) {
      values['valuationMode'] = 'manual';
    } else if (kind != AssetKind.debt &&
        kind != AssetKind.deposit &&
        !_receivable) {
      values['valuationMode'] = 'pending';
    }
    if (_reference case final reference?) {
      if (!reference.isCurrent(DateTime.now())) {
        throw const FormatException(
          'Giá tham khảo đã cũ. Vui lòng tra cứu lại.',
        );
      }
      values.addAll(reference.metadata);
    }
    if (_document case final document?) {
      values['attachmentReference'] = document.name;
      values['attachmentUri'] = document.reference;
    } else if (_value('attachmentReference').isNotEmpty) {
      values['attachmentReference'] = _value('attachmentReference');
    }
    if (_currency != 'VND') {
      values['currency'] = _currency;
      values['conversionRate'] = _decimal('conversionRate')!;
      if (_quantified) values['originalUnitPrice'] = _decimal('unitPrice')!;
    }
    return values;
  }

  int get _attachmentLimit => switch (kind) {
    AssetKind.deposit || AssetKind.retirement => 15,
    AssetKind.insurance || AssetKind.other || AssetKind.debt => 25,
    _ => 10,
  };

  Future<void> _pickDocument() async {
    if (_selectingDocument || _saving) return;
    setState(() {
      _selectingDocument = true;
      _error = null;
    });
    try {
      final file = await LocalDocuments.pick(
        maxBytes: _attachmentLimit * 1024 * 1024,
      );
      if (file != null && mounted) setState(() => _document = file);
    } on LocalDocumentException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _selectingDocument = false);
    }
  }

  Widget _documentInput() {
    final document = _document;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(document?.name ?? 'Đính kèm chứng từ (tùy chọn)'),
            const SizedBox(height: 4),
            Text('PDF, PNG hoặc JPG, tối đa $_attachmentLimit MB'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _selectingDocument ? null : _pickDocument,
                  icon: const Icon(Icons.attach_file),
                  label: Text(document == null ? 'Chọn tệp' : 'Đổi tệp'),
                ),
                if (document != null)
                  TextButton(
                    onPressed: _selectingDocument
                        ? null
                        : () => setState(() => _document = null),
                    child: const Text('Bỏ tệp'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  PositionFinancing? _financing() {
    if (!_usesFinancing) return null;
    return PositionFinancing(
      lender: _value('lender'),
      originalPrincipal: _money('originalPrincipal'),
      outstandingPrincipal: _money('outstandingPrincipal'),
      details: {
        'institution': _value('lender'),
        'annualRate': ?_decimal('loanRate'),
        if (_value('loanPayment').isNotEmpty)
          'payment': _money('loanPayment').toString(),
        if (_value('loanDueDate').isNotEmpty) 'dueDate': _value('loanDueDate'),
      },
    );
  }

  Future<void> _save() async {
    if (_saving || _selectingDocument || _walletBusy) return;
    if (_walletMode) {
      final checked = DateTime.tryParse(_walletCheckedAt ?? '');
      final qty = _decimal('quantity');
      if (checked == null ||
          DateTime.now().difference(checked).abs() >
              const Duration(minutes: 10) ||
          qty == null ||
          !PortfolioDecimal.parse(qty).isPositive) {
        setState(
          () => _error = 'Hãy đọc lại số dư ví hợp lệ lớn hơn 0 trước khi lưu.',
        );
        return;
      }
      final address = _value('walletAddress');
      final key =
          address.startsWith('0x') || address.toLowerCase().startsWith('bc1')
          ? address.toLowerCase()
          : address;
      if (widget.store.positions.any((p) {
        final existing = p.details['walletAddress'] ?? '';
        final normalized =
            existing.startsWith('0x') ||
                existing.toLowerCase().startsWith('bc1')
            ? existing.toLowerCase()
            : existing;
        return !p.closed &&
            p.kind == kind &&
            p.symbol == _value('symbol').toUpperCase() &&
            normalized == key;
      })) {
        setState(
          () => _error =
              'Địa chỉ này đã có hồ sơ tài sản. Không thêm trùng số dư.',
        );
        return;
      }
    }
    if (!_formKey.currentState!.validate()) {
      setState(
        () => _error = 'Kiểm tra các trường bắt buộc đang được đánh dấu.',
      );
      return;
    }
    final dateError = _dateError();
    if (dateError != null) {
      setState(() => _error = dateError);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final symbol = _value('symbol').toUpperCase();
      final name = _suggestedName;
      final details = _details();
      final account = _newPurchase && !_usesFinancing ? _account : null;
      await widget.store.createPosition(
        kind: kind,
        name: name,
        symbol: symbol,
        quantity: _quantified ? _decimal('quantity')! : '1',
        cost: _cost,
        marketValue: _current,
        accountId: account,
        date: _date,
        details: details,
        debitAccount: account != null,
        operationLabel: !_receivable && _operations.length > 1
            ? _operation
            : '',
        financing: _financing(),
        initialUnitPriceVnd: _initialPriceVnd,
        initialFee: _money('fee') + _money('tax'),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on PortfolioException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Exception {
      if (mounted) {
        setState(() => _error = 'Chưa thể lưu tài sản. Vui lòng thử lại.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  bool _showSpec(PortfolioField spec) =>
      spec.isVisible(_values) &&
      !(kind == AssetKind.stock && spec.key == 'exchange') &&
      ![
        'valuationDate',
        'valuationSource',
        'transactionHash',
        'policyValue',
        'hasDebt',
        'lender',
        'originalPrincipal',
        'outstandingPrincipal',
        'loanRate',
        'loanPayment',
        'loanDueDate',
      ].contains(spec.key) &&
      !(_walletMode &&
          ['storageType', 'institution', 'network'].contains(spec.key));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sourceType = _currency == 'VND'
        ? PortfolioFieldType.money
        : PortfolioFieldType.decimal;
    final isDebt = kind == AssetKind.debt;
    final amountText = _quantified
        ? kind.unitPriceLabel
        : _isRealEstate
        ? 'Giá mua toàn bộ bất động sản'
        : kind.costLabel;
    return Scaffold(
      appBar: AppBar(title: Text('Thêm ${kind.label}')),
      body: SafeArea(
        bottom: false,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 660),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PortfolioSection(
                      title: 'Thông tin ${kind.label}',
                      children: [
                        if (kind == AssetKind.stock)
                          _stockSelector()
                        else if (assetCatalog.containsKey(kind)) ...[
                          _assetSelector(),
                          if (_selectedCatalogLabel ==
                              'Không có trong danh mục') ...[
                            if (kind.symbolLabel case final label?)
                              _text('symbol', label, required: true),
                            _text('name', kind.nameLabel, required: true),
                          ],
                        ] else ...[
                          if (kind.symbolLabel case final label?)
                            _text(
                              'symbol',
                              label,
                              required: true,
                              hint: kind == AssetKind.bond
                                  ? 'Mã giao dịch trên HNX hoặc sao kê'
                                  : 'Mã chính xác trên hợp đồng / sao kê',
                            ),
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: const Text('Tên hồ sơ tự động'),
                            subtitle: Text(_suggestedName),
                          ),
                        ],
                      ],
                    ),
                    for (final group in groups)
                      PortfolioSection(
                        title: group.title == 'Cho thuê và khoản vay'
                            ? 'Cho thuê và thu nhập'
                            : group.title == 'Chi phí sở hữu và khoản vay'
                            ? 'Chi phí sở hữu xe'
                            : group.title,
                        children: [
                          for (final spec in group.fields)
                            if (_showSpec(spec)) _extra(spec),
                        ],
                      ),
                    if (kind == AssetKind.realEstate ||
                        kind == AssetKind.vehicle)
                      PortfolioSection(
                        title: 'Khoản vay tài trợ tài sản',
                        icon: Icons.account_balance_outlined,
                        description:
                            'Khoản nợ được ghi riêng, không cộng vào giá trị tài sản.',
                        children: [
                          for (final spec in groups.expand((g) => g.fields))
                            if ([
                                  'hasDebt',
                                  'lender',
                                  'originalPrincipal',
                                  'outstandingPrincipal',
                                  'loanRate',
                                  'loanPayment',
                                  'loanDueDate',
                                ].contains(spec.key) &&
                                spec.isVisible(_values))
                              _extra(spec),
                        ],
                      ),
                    if (_quantified)
                      PortfolioSection(
                        title: 'Số lượng đang nắm giữ',
                        icon: Icons.account_balance_wallet_outlined,
                        description:
                            'Số lượng tài sản, không phải số tiền thanh toán.',
                        children: [
                          if (kind == AssetKind.crypto) _walletPanel(),
                          if (!_walletMode)
                            _text(
                              'quantity',
                              'Số lượng',
                              type: PortfolioFieldType.decimal,
                              required: true,
                              positive: true,
                              suffix: _unit.isEmpty ? null : _unit,
                            ),
                        ],
                      ),
                    PortfolioSection(
                      title: isDebt
                          ? 'Gốc vay và ngày giải ngân'
                          : kind == AssetKind.deposit
                          ? 'Gốc tiền gửi và ngày gửi'
                          : 'Giao dịch ghi nhận và giá vốn',
                      icon: Icons.receipt_long_outlined,
                      description: _walletMode
                          ? 'Ghi giá vốn bình quân thực tế của số dư đã đọc. Không tạo giao dịch mua hoặc trừ tiền.'
                          : 'Thông tin lịch sử, độc lập với báo giá hiện tại.',
                      children: [
                        if (_operations.length > 1 &&
                            !_walletMode &&
                            !_receivable)
                          _options(
                            'operation',
                            'Loại giao dịch',
                            _operations,
                            initialValue: _operation,
                            required: true,
                            wrap: true,
                          ),
                        if (_walletMode)
                          Text(
                            'Ngày ghi nhận số dư: ${portfolioDate(context, _date)}',
                          )
                        else
                          PortfolioDateInput(
                            label: kind.startLabel,
                            required: true,
                            value: _date,
                            onChanged: (date) => setState(() {
                              _date = date!;
                              if (kind == AssetKind.deposit) {
                                _selectDepositTerm(_values['term']);
                              }
                              _error = null;
                            }),
                          ),
                        if (kind == AssetKind.crypto || kind == AssetKind.other)
                          _options(
                            'currency',
                            'Đơn vị tiền của giá vốn',
                            kind == AssetKind.crypto
                                ? ['VND', 'USDT', 'USD']
                                : ['VND', 'USD', 'EUR'],
                            initialValue: _currency,
                            required: true,
                            wrap: true,
                          ),
                        if (_currency != 'VND')
                          _text(
                            'conversionRate',
                            'Tỷ giá tại thời điểm giao dịch sang VND',
                            type: PortfolioFieldType.decimal,
                            required: true,
                            positive: true,
                            suffix: 'VND / $_currency',
                          ),
                        _text(
                          _quantified ? 'unitPrice' : 'cost',
                          _walletMode
                              ? 'Giá vốn bình quân mỗi coin (0 nếu thực sự không có vốn)'
                              : _receivable
                              ? 'Số tiền gốc còn phải thu'
                              : amountText,
                          type: sourceType,
                          required: !_costCanBeZero || _quantified,
                          positive: !_costCanBeZero,
                          suffix: _currency == 'VND' ? '₫' : _currency,
                        ),
                        if (_canHaveFees)
                          _text(
                            'fee',
                            kind == AssetKind.crypto
                                ? 'Phí mạng lưới / sàn đã trả (chưa gồm trong giá vốn)'
                                : 'Phí giao dịch / chi phí phát sinh',
                            type: PortfolioFieldType.money,
                            suffix: '₫',
                          ),
                        if (_quantified && kind != AssetKind.crypto)
                          _text(
                            'tax',
                            'Thuế & phí khác',
                            type: PortfolioFieldType.money,
                            suffix: '₫',
                          ),
                        if (kind == AssetKind.crypto && !_walletMode)
                          _text(
                            'transactionHash',
                            'Mã giao dịch (TxID / Hash)',
                          ),
                      ],
                    ),
                    if (_newPurchase &&
                        !_usesFinancing &&
                        widget.store.accounts.isNotEmpty)
                      PortfolioSection(
                        title: 'Tài khoản thanh toán',
                        icon: Icons.payments_outlined,
                        description:
                            'Chỉ trừ tiền khi bạn chọn tài khoản cho giao dịch mua / gửi mới.',
                        children: [
                          PortfolioAccountInput(
                            hidden: widget.store.balanceHidden,
                            accounts: widget.store.accounts,
                            value: _account,
                            label: 'Trừ tiền từ tài khoản',
                            onChanged: (account) => setState(() {
                              _account = account;
                              _error = null;
                            }),
                          ),
                        ],
                      ),
                    if (kind.currentLabel != null && !_receivable)
                      PortfolioSection(
                        title: isDebt
                            ? 'Dư nợ hiện tại'
                            : kind == AssetKind.insurance
                            ? 'Giá trị hoàn lại và tài khoản hợp đồng'
                            : 'Định giá hiện tại',
                        icon: Icons.show_chart,
                        description: isDebt
                            ? 'Dư nợ gốc còn phải trả, không phải gốc vay ban đầu.'
                            : 'Giá trị hiện tại luôn tách biệt với giá vốn.',
                        children: [
                          if (_supportsQuote || _lookupTypedSymbol)
                            _quotePanel(),
                          if (_supportsReference &&
                              widget.verificationApi != null) ...[
                            OutlinedButton.icon(
                              onPressed: _lookUpReference,
                              icon: const Icon(Icons.manage_search),
                              label: const Text('Tra giá tham khảo'),
                            ),
                            if (_reference case final reference?)
                              Text(
                                '${reference.source} · ${PortfolioAmounts.formatVnd(reference.minimum)}'
                                ' – ${PortfolioAmounts.formatVnd(reference.maximum)}',
                              ),
                          ],
                          if (!_quoteApplied)
                            _text(
                              'current',
                              _isRealEstate
                                  ? 'Định giá toàn bộ bất động sản'
                                  : kind == AssetKind.bond
                                  ? 'Tổng giá trị trái phiếu hiện tại'
                                  : kind == AssetKind.fund
                                  ? 'Tổng giá trị quỹ hiện tại'
                                  : kind.currentLabel!,
                              type: PortfolioFieldType.money,
                              required:
                                  isDebt ||
                                  kind == AssetKind.retirement ||
                                  _walletMode,
                              suffix: '₫',
                            ),
                          if (!_supportsQuote &&
                              !_supportsReference &&
                              !_lookupTypedSymbol)
                            const Text(
                              'Nguồn giá: hồ sơ / định giá thủ công (chưa có nguồn tự động).',
                            ),
                          if (!_quoteApplied &&
                              !_walletMode &&
                              !isDebt &&
                              kind != AssetKind.retirement &&
                              kind != AssetKind.insurance &&
                              _value('current').isEmpty)
                            const Text(
                              'Nếu bỏ trống, hệ thống tạm ghi giá trị theo giá vốn trước phí; không phải giá thị trường.',
                            ),
                          for (final spec in groups.expand((g) => g.fields))
                            if ([
                                  'valuationDate',
                                  'valuationSource',
                                  'policyValue',
                                ].contains(spec.key) &&
                                spec.isVisible(_values))
                              _extra(spec),
                        ],
                      ),
                    if (kind == AssetKind.deposit)
                      const PortfolioSection(
                        title: 'Giá trị tiền gửi',
                        icon: Icons.savings_outlined,
                        children: [
                          Text(
                            'Giá trị hiện tại là gốc đã ghi nhận. Lãi đáo hạn tính dự kiến theo kỳ hạn; không phải số dư đồng bộ từ ngân hàng.',
                          ),
                        ],
                      ),
                    PortfolioSection(
                      title: 'Thị trường & biểu đồ',
                      icon: Icons.insights_outlined,
                      description: kind == AssetKind.fund
                          ? 'NAV theo kỳ công bố và các lần mua đã ghi nhận.'
                          : 'Lịch sử giá từ nguồn bên ngoài và các lần mua đã ghi nhận.',
                      children: [_marketHistoryPanel()],
                    ),
                    PortfolioSection(
                      title: 'Tổng hợp trước khi lưu',
                      icon: Icons.calculate_outlined,
                      children: [_summary()],
                    ),
                    PortfolioSection(
                      title: 'Ghi chú và chứng từ',
                      children: [
                        _text(
                          'note',
                          'Ghi chú (tùy chọn)',
                          type: PortfolioFieldType.note,
                        ),
                        if (LocalDocuments.available)
                          _documentInput()
                        else
                          _text(
                            'attachmentReference',
                            'Tham chiếu chứng từ (tùy chọn)',
                            hint: 'Ví dụ: số hợp đồng hoặc biên lai',
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(18, 8, 18, 14),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error case final message?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      message,
                      style: TextStyle(color: theme.colorScheme.error),
                      textAlign: TextAlign.center,
                    ),
                  ),
                FilledButton.icon(
                  onPressed: _saving || _selectingDocument || _walletBusy
                      ? null
                      : _save,
                  icon: _saving
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add),
                  label: Text('Thêm ${kind.label}'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _summary() {
    final isDebt = kind == AssetKind.debt;
    final isDeposit = kind == AssetKind.deposit;
    try {
      final formatter = PortfolioAmounts.formatVnd;
      return PortfolioSummaryCard(
        label: isDebt
            ? 'Dư nợ hiện tại'
            : isDeposit
            ? 'Giá trị đáo hạn dự kiến'
            : 'Tổng vốn đầu tư',
        amount: isDebt
            ? _current
            : isDeposit
            ? _cost + _depositInterest
            : _ownedShare(_cost),
        rows: {
          if (_quantified)
            'Số lượng':
                '${_value('quantity').isEmpty ? '0' : _value('quantity')} $_unit'
                    .trim(),
          if (_quantified) 'Giá trị vốn trước phí': formatter(_tradeAmount),
          if (_canHaveFees)
            'Tổng phí và thuế': formatter(_money('fee') + _money('tax')),
          if (_isRealEstate)
            'Giá trị phần sở hữu': formatter(_ownedShare(_current))
          else if (!isDeposit && !isDebt)
            kind.currentLabel!: formatter(_current),
          if (_quantified && _quoteApplied)
            'Lãi / lỗ ước tính': formatter(_current - _cost),
          if (isDebt) 'Gốc vay ban đầu': formatter(_cost),
          if (isDeposit) 'Gốc tiền gửi': formatter(_cost),
          if (isDeposit)
            'Lãi dự kiến (365 ngày / năm)': formatter(_depositInterest),
        },
      );
    } on FormatException catch (error) {
      return Text(error.message);
    }
  }
}
