import '../../domain/entities/asset_summary.dart';

final class AssetSummaryModel {
  const AssetSummaryModel({
    required this.id,
    required this.ownershipCategoryId,
    required this.name,
    required this.assetTypeCode,
    required this.currencyCode,
    required this.value,
    this.isDemo = false,
    this.hasValuation = true,
  });

  factory AssetSummaryModel.fromJson(Map<String, Object?> json) {
    final rawValue =
        json['currentValue'] ??
        json['value'] ??
        (json.containsKey('currentValue') ? '0' : null);

    if (rawValue is! String ||
        rawValue.isEmpty ||
        rawValue != rawValue.trim() ||
        !_decimalPattern.hasMatch(rawValue)) {
      throw const FormatException(
        'currentValue/value phải là chuỗi số thập phân hợp lệ.',
      );
    }

    final isDemo = json['isDemo'] ?? json['is_demo'] ?? false;

    if (isDemo is! bool) {
      throw const FormatException('isDemo không hợp lệ.');
    }

    return AssetSummaryModel(
      id: _requiredString(json, ['assetId', 'id']),
      ownershipCategoryId: _requiredString(json, [
        'ownershipCategoryId',
        'ownership_category_id',
      ]),
      name: _requiredString(json, ['assetName', 'name']),
      assetTypeCode: _requiredString(json, [
        'assetTypeCode',
        'asset_type_code',
      ]),
      currencyCode: _requiredString(json, [
        'valuationCurrencyCode',
        'currencyCode',
        'currency_code',
      ]),
      value: rawValue,
      hasValuation: json['currentValue'] != null || json['value'] != null,
      isDemo: isDemo,
    );
  }

  static final _decimalPattern = RegExp(r'^(0|[1-9]\d*)(\.\d+)?$');

  final String id;
  final String ownershipCategoryId;
  final String name;
  final String assetTypeCode;
  final String currencyCode;
  final String value;
  final bool isDemo;
  final bool hasValuation;

  AssetSummary toEntity() => AssetSummary(
    id: id,
    ownershipCategoryId: ownershipCategoryId,
    name: name,
    assetTypeCode: assetTypeCode,
    currencyCode: currencyCode,
    value: value,
    hasValuation: hasValuation,
    isDemo: isDemo,
  );

  static String _requiredString(Map<String, Object?> json, List<String> keys) {
    for (final key in keys) {
      final value = json[key];

      if (value is String && value.trim().isNotEmpty) {
        return value.trim();
      }
    }

    throw FormatException(
      'Thiếu trường ${keys.join('/')} trong dữ liệu tài sản.',
    );
  }
}
