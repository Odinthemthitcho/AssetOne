import 'portfolio_models.dart';

/// Whether a saved variant contains only a model year.
bool isYearInVehicleVariant(String? variant) =>
    RegExp(r'^(?:19\d{2}|20\d{2}|2100)$').hasMatch(variant?.trim() ?? '');

/// A dated reference price with the scope and origin of the lookup.
final class ReferenceValuation {
  ReferenceValuation.fromData(Object? data, this.kind) {
    if (data is! Map<String, Object?> ||
        data['kind'] != kind.name ||
        data['currency'] != 'VND' ||
        data['source'] is! String ||
        data['sourceUrl'] is! String ||
        data['fetchedAt'] is! String ||
        data['identity'] is! Map) {
      throw const FormatException('Dữ liệu định giá không hợp lệ.');
    }
    final price = _money(data['estimate']);
    final low = _money(data['low']);
    final high = _money(data['high']);
    final at = DateTime.tryParse(data['fetchedAt'] as String);
    final url = Uri.tryParse(data['sourceUrl'] as String);
    final basis = kind == AssetKind.vehicle
        ? 'provider_estimate'
        : 'asking_price_comparables';
    if (price == null ||
        low == null ||
        high == null ||
        price < low ||
        price > high ||
        at == null ||
        url == null ||
        url.scheme != 'https' ||
        url.host.isEmpty ||
        data['basis'] != basis) {
      throw const FormatException(
        'Khoảng giá hoặc nguồn tham khảo không hợp lệ.',
      );
    }
    estimate = price;
    minimum = low;
    maximum = high;
    fetchedAt = at;
    source = data['source'] as String;
    sourceUrl = url;
    identity = Map.unmodifiable(
      (data['identity'] as Map).map(
        (key, value) => MapEntry(key.toString(), value?.toString() ?? ''),
      ),
    );
    sampleCount = data['sampleCount'] is int ? data['sampleCount'] as int : 0;
    samples = List.unmodifiable(
      (data['samples'] as List? ?? const [])
          .whereType<Map<String, Object?>>()
          .map(ComparableProperty.fromData),
    );
    if (kind == AssetKind.realEstate &&
        (sampleCount < 3 || samples.length < 2)) {
      throw const FormatException('Chưa đủ tin rao so sánh.');
    }
  }

  final AssetKind kind;
  late final int estimate;
  late final int minimum;
  late final int maximum;
  late final DateTime fetchedAt;
  late final String source;
  late final Uri sourceUrl;
  late final Map<String, String> identity;
  late final int sampleCount;
  late final List<ComparableProperty> samples;

  /// Whether the result is recent enough to apply to a new ledger entry.
  bool isCurrent(DateTime now) =>
      now.difference(fetchedAt) <= const Duration(minutes: 30) &&
      fetchedAt.difference(now) <= const Duration(minutes: 5);

  Map<String, String> get metadata => {
    'valuationMode': 'reference',
    'referenceSource': source,
    'referenceUrl': sourceUrl.toString(),
    'referenceFetchedAt': fetchedAt.toUtc().toIso8601String(),
    'referenceLow': minimum.toString(),
    'referenceHigh': maximum.toString(),
    'referenceEstimate': estimate.toString(),
    'referenceSampleCount': sampleCount.toString(),
    'referenceScope': kind == AssetKind.vehicle
        ? [
            identity['brand'],
            identity['model'],
            identity['year'],
            identity['variant'],
            '${identity['mileage']} km',
          ].whereType<String>().where((v) => v.isNotEmpty).join(' · ')
        : [
            identity['district'],
            identity['ward'],
            identity['street'],
            '${identity['areaM2']} m²',
          ].whereType<String>().where((v) => v.isNotEmpty).join(' · '),
  };

  static int? _money(Object? raw) {
    final value = raw is String ? int.tryParse(raw) : null;
    return value != null && value > 0 && value <= PortfolioAmounts.maxVnd
        ? value
        : null;
  }
}

/// A public asking-price observation used in a property estimate.
final class ComparableProperty {
  ComparableProperty.fromData(Map<String, Object?> row)
    : url = Uri.parse(row['url'] as String),
      observedAt = DateTime.parse(row['observedAt'] as String),
      price = ReferenceValuation._money(row['price']) ?? 0,
      area = row['areaM2'] as String {
    if (url.scheme != 'https' || url.host.isEmpty || price == 0) {
      throw const FormatException('Tin rao tham khảo không hợp lệ.');
    }
  }

  final Uri url;
  final DateTime observedAt;
  final int price;
  final String area;
}

/// Removes provenance when a price is overwritten manually.
Map<String, String> clearReferenceValuation(Map<String, String> details) =>
    Map.of(details)..removeWhere((key, _) => key.startsWith('reference'));
