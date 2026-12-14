import 'portfolio_models.dart';

bool supportsMarketQuote(AssetKind kind, String symbol) {
  final value = symbol.trim().toUpperCase();
  return switch (kind) {
    AssetKind.metal => RegExp(
      r'^(SJC|SJCRING)-(LUONG|CHI|GRAM)$',
    ).hasMatch(value),
    AssetKind.fund ||
    AssetKind.bond => RegExp(r'^[A-Z0-9][A-Z0-9-]{1,29}$').hasMatch(value),
    AssetKind.stock ||
    AssetKind.foreignCurrency => RegExp(r'^[A-Z]{3}$').hasMatch(value),
    AssetKind.etf ||
    AssetKind.crypto => RegExp(r'^[A-Z0-9]{2,12}$').hasMatch(value),
    _ => false,
  };
}

// Exact product mapping; do not infer other brands or purity from their names.
String goldMarketSymbol(String type, String brand, String unit) {
  final product = type == 'Vàng SJC' && brand == 'SJC'
      ? 'SJC'
      : type == 'Vàng nhẫn 9999' && brand == 'SJC'
      ? 'SJCRING'
      : '';
  final code = switch (unit) {
    'Lượng' => 'LUONG',
    'Chỉ' => 'CHI',
    'Gram' => 'GRAM',
    _ => '',
  };
  return product.isEmpty || code.isEmpty ? '' : '$product-$code';
}

String marketSymbolForPosition(Position p) => p.kind == AssetKind.metal
    ? goldMarketSymbol(
        p.details['metalType'] ?? '',
        p.details['institution'] ?? '',
        p.details['unit'] ?? '',
      )
    : p.symbol.trim().toUpperCase();

bool isQuoteFresh(AssetKind kind, DateTime observed, DateTime now) {
  final age = now.difference(observed);
  return age >= const Duration(minutes: -5) &&
      age <=
          (kind == AssetKind.crypto
              ? const Duration(hours: 1)
              : const Duration(days: 7));
}

/// Use the Vietnamese session date for listed securities, funds and bonds.
DateTime marketDisplayDate(AssetKind? kind, DateTime observed) =>
    (kind == AssetKind.stock ||
            kind == AssetKind.etf ||
            kind == AssetKind.bond ||
            kind == AssetKind.fund) &&
        observed.isUtc
    ? observed.add(const Duration(hours: 7))
    : observed.toLocal();

final class MarketQuote {
  MarketQuote.fromJson(Map data, AssetKind expectedKind, String expectedSymbol)
    : kind = expectedKind,
      symbol = expectedSymbol.trim().toUpperCase(),
      unitPrice = _price(data['unitPrice']),
      source = data['source'] is String ? data['source'] as String : '',
      observedDateOnly = _isDateOnly(data['observedAt']),
      observedAt = _date(data['observedAt']),
      fetchedAt = _date(data['fetchedAt']) {
    if (data['kind'] != kind.name ||
        data['symbol'] != symbol ||
        data['currency'] != 'VND' ||
        source.isEmpty ||
        !isQuoteFresh(kind, observedAt, DateTime.now()) ||
        fetchedAt.isAfter(DateTime.now().add(const Duration(minutes: 5))) ||
        observedAt.isAfter(fetchedAt.add(const Duration(minutes: 5)))) {
      throw const FormatException('Báo giá không hợp lệ hoặc đã quá hạn.');
    }
  }
  final AssetKind kind;
  final String symbol;
  final String unitPrice;
  final String source;
  final DateTime observedAt;
  final DateTime fetchedAt;
  final bool observedDateOnly;

  static bool _isDateOnly(Object? value) =>
      value is String && RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value);

  static DateTime _date(Object? value) {
    final dateOnly = _isDateOnly(value);
    final date = value is String
        ? DateTime.tryParse(dateOnly ? '${value}T00:00:00Z' : value)
        : null;
    if (date == null ||
        (dateOnly && date.toIso8601String().substring(0, 10) != value)) {
      throw const FormatException('Nguồn giá thiếu thời điểm cập nhật.');
    }
    return date;
  }

  static String _price(Object? value) {
    if (value is! num ||
        !value.isFinite ||
        value <= 0 ||
        value > PortfolioAmounts.maxVnd) {
      throw const FormatException('Đơn giá không hợp lệ.');
    }
    final text = value.toString();
    final decimal = PortfolioAmounts.parseDecimal(
      text.contains(RegExp('[eE]')) ? value.toStringAsFixed(18) : text,
    );
    if (decimal == null || !PortfolioDecimal.parse(decimal).isPositive) {
      throw const FormatException('Đơn giá không hợp lệ.');
    }
    return decimal;
  }

  int valueFor(String quantity) =>
      PortfolioAmounts.product(quantity, unitPrice);
  Map<String, String> get metadata => {
    'valuationMode': 'market',
    'valuationSource': source,
    'quoteObservedAt': observedAt.toIso8601String(),
    'quoteDateOnly': observedDateOnly.toString(),
    'quoteFetchedAt': fetchedAt.toIso8601String(),
    'quoteUnitPrice': unitPrice,
  };
}

Map<String, String> clearMarketQuote(
  Map<String, String> details, {
  bool manual = false,
}) {
  return Map<String, String>.of(details)
    ..remove('valuationSource')
    ..remove('quoteObservedAt')
    ..remove('quoteDateOnly')
    ..remove('quoteFetchedAt')
    ..remove('quoteUnitPrice')
    ..['valuationMode'] = manual
        ? 'manual'
        : (details['valuationMode'] == 'manual' ? 'manual' : 'market');
}

String valuationLabel(Position p) {
  if (p.details['valuationMode'] == 'reference') {
    final at = DateTime.tryParse(p.details['referenceFetchedAt'] ?? '');
    final source = p.details['referenceSource'] ?? '';
    if (at != null && source.isNotEmpty) {
      final day = at.toLocal().toIso8601String().substring(0, 10);
      return 'Giá tham khảo · $source · $day\n${p.details['referenceScope'] ?? ''}';
    }
  }
  final date = DateTime.tryParse(p.details['quoteObservedAt'] ?? '');
  final source = p.details['valuationSource'];
  if (p.details['valuationMode'] != 'manual' &&
      date != null &&
      source != null &&
      p.details['quoteUnitPrice'] != null) {
    final showDayOnly =
        p.details['quoteDateOnly'] == 'true' ||
        p.kind == AssetKind.bond ||
        p.kind == AssetKind.fund;
    final displayDate =
        (showDayOnly ? marketDisplayDate(p.kind, date) : date.toLocal())
            .toIso8601String();
    final day = showDayOnly
        ? displayDate.substring(0, 10)
        : displayDate.substring(0, 16).replaceFirst('T', ' ');
    final stale = !isQuoteFresh(p.kind, date, DateTime.now());
    return '${stale ? 'Giá cũ' : 'Giá tham khảo'} · $source\n$day · ${p.details['quoteUnitPrice']} ₫/đơn vị';
  }
  if (p.details['valuationMode'] == 'manual') return 'Định giá thủ công';
  if (p.details['valuationMode'] == 'trade') return 'Giá giao dịch đã ghi nhận';
  if (p.tracksHoldingProfit && !p.hasValuation) return 'Chờ định giá hiện tại';
  return supportsMarketQuote(p.kind, marketSymbolForPosition(p))
      ? 'Chưa đồng bộ giá · giá ghi nhận'
      : 'Giá ghi nhận thủ công / hợp đồng';
}
