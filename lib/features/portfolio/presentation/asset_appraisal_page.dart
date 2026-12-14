import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/portfolio_models.dart';
import '../domain/reference_valuation.dart';

/// Looks up a reference value using only the attributes shown on this form.
class AssetAppraisalPage extends StatefulWidget {
  const AssetAppraisalPage({
    required this.kind,
    required this.api,
    required this.initial,
    super.key,
  });

  final AssetKind kind;
  final ApiClient api;
  final Map<String, String> initial;

  @override
  State<AssetAppraisalPage> createState() => _AssetAppraisalPageState();
}

class _AssetAppraisalPageState extends State<AssetAppraisalPage> {
  final _form = GlobalKey<FormState>();
  late final Map<String, TextEditingController> _fields;
  List<String> _variants = const [];
  String? _variant;
  String? _savedVariant;
  late String _listingType;
  bool _loading = false;
  String? _error;
  ReferenceValuation? _result;

  bool get _vehicle => widget.kind == AssetKind.vehicle;

  @override
  void initState() {
    super.initState();
    final savedVariant = widget.initial['variant']?.trim() ?? '';
    if (savedVariant.isNotEmpty && !isYearInVehicleVariant(savedVariant)) {
      _savedVariant = savedVariant;
    }
    _listingType = widget.initial['listingType'] == 'nha' ? 'nha' : 'dat';
    _fields = {
      for (final key
          in _vehicle
              ? ['brand', 'model', 'year', 'mileage']
              : ['district', 'ward', 'street', 'areaM2'])
        key: TextEditingController(text: widget.initial[key]),
    };
  }

  @override
  void dispose() {
    for (final controller in _fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _value(String key) => _fields[key]?.text.trim() ?? '';

  Map<String, Object?> get _car => {
    'brand': _value('brand'),
    'model': _value('model'),
    'year': int.tryParse(_value('year')),
  };

  void _changed({bool identity = false}) {
    if (_result == null && _error == null && !identity) return;
    setState(() {
      _result = null;
      _error = null;
      if (identity) {
        _variants = const [];
        _variant = null;
        _savedVariant = null;
      }
    });
  }

  Future<void> _loadVariants() async {
    final response = await widget.api.post(
      '/api/valuation/vehicle/variants',
      body: _car,
    );
    if (!mounted) return;
    final data = response['data'];
    final items = data is Map ? data['items'] : null;
    if (items is! List) {
      throw const FormatException('Danh mục phiên bản không hợp lệ.');
    }
    final variants = items
        .whereType<String>()
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty && !isYearInVehicleVariant(name))
        .toSet()
        .toList(growable: false);
    final wanted = (_variant ?? _savedVariant)?.toLowerCase();
    setState(() {
      _variants = variants;
      _variant = variants
          .where((name) => name.toLowerCase() == wanted)
          .firstOrNull;
      _savedVariant = null;
    });
  }

  Future<void> _request({bool catalog = false}) async {
    if (_loading) return;
    if (catalog) {
      final year = int.tryParse(_value('year'));
      if (_value('brand').isEmpty ||
          _value('model').isEmpty ||
          year == null ||
          year < 1990 ||
          year > DateTime.now().year + 1) {
        setState(
          () => _error = 'Nhập hãng, dòng xe và năm sản xuất để tra phiên bản.',
        );
        return;
      }
    } else if (_form.currentState?.validate() != true) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      if (_vehicle && (catalog || _savedVariant != null)) {
        await _loadVariants();
        if (!mounted) return;
        if (catalog) {
          if (_variants.isEmpty) {
            setState(
              () => _error =
                  'Chưa có phiên bản chi tiết. Bạn có thể tra theo dòng xe và năm sản xuất.',
            );
          }
          return;
        }
      }
      final variant = _variant;
      final response = await widget.api.post(
        _vehicle ? '/api/valuation/vehicle' : '/api/valuation/property',
        body: _vehicle
            ? {
                ..._car,
                'mileage': int.tryParse(_value('mileage')),
                if (variant != null && variant.isNotEmpty) 'variant': variant,
              }
            : {
                'listingType': _listingType,
                'district': _value('district'),
                'ward': _value('ward'),
                if (_value('street').isNotEmpty) 'street': _value('street'),
                'areaM2': PortfolioAmounts.parseDecimal(_value('areaM2')),
              },
      );
      if (!mounted) return;
      final quote = ReferenceValuation.fromData(response['data'], widget.kind);
      setState(() => _result = quote);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on TypeError {
      if (mounted) {
        setState(() => _error = 'Nguồn giá trả dữ liệu không hợp lệ.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Widget _field(
    String key,
    String label, {
    bool required = true,
    bool number = false,
  }) {
    return TextFormField(
      controller: _fields[key],
      enabled: !_loading,
      decoration: InputDecoration(labelText: label),
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      textInputAction: TextInputAction.next,
      onChanged: (_) => _changed(identity: _vehicle && key != 'mileage'),
      validator: (value) => _validate(key, value?.trim() ?? '', required),
    );
  }

  String? _validate(String key, String value, bool required) {
    if (value.isEmpty) return required ? 'Vui lòng nhập thông tin.' : null;
    final integer = int.tryParse(value);
    if (key == 'year' &&
        (integer == null ||
            integer < 1990 ||
            integer > DateTime.now().year + 1)) {
      return 'Năm sản xuất chưa hợp lệ.';
    }
    if (key == 'mileage' &&
        (integer == null || integer < 0 || integer > 1000000)) {
      return 'Nhập số km từ 0 đến 1.000.000.';
    }
    if (key == 'areaM2') {
      final area = PortfolioAmounts.parseDecimal(value);
      if (area == null ||
          !RegExp(r'^\d{1,7}(\.\d{1,3})?$').hasMatch(area) ||
          !PortfolioDecimal.parse(area).isPositive) {
        return 'Nhập diện tích dương, tối đa ba số lẻ.';
      }
    }
    if (value.length > 80) return 'Vui lòng nhập tên ngắn gọn.';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    return Scaffold(
      appBar: AppBar(
        title: Text(_vehicle ? 'Tra giá ô tô' : 'So sánh giá bất động sản'),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    _vehicle
                        ? 'Vucar tra theo hãng, dòng, năm và số km. Chọn phiên bản để thu hẹp khoảng giá.'
                        : 'Nguồn tin rao hiện hỗ trợ TP.HCM. Chỉ nhập khu vực và tên đường nếu biết.',
                  ),
                  const SizedBox(height: 12),
                  ...(_vehicle ? _vehicleFields() : _propertyFields()),
                  if (_error case final message?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _loading ? null : _request,
                    icon: const Icon(Icons.search),
                    label: Text(
                      _loading ? 'Đang tra cứu…' : 'Lấy giá tham khảo',
                    ),
                  ),
                  if (result != null && !_loading)
                    _AppraisalResult(
                      result: result,
                      onApply: () => Navigator.pop(context, result),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _vehicleFields() => [
    _field('brand', 'Hãng xe'),
    const SizedBox(height: 8),
    _field('model', 'Dòng xe'),
    const SizedBox(height: 8),
    _field('year', 'Năm sản xuất', number: true),
    const SizedBox(height: 8),
    _field('mileage', 'Quãng đường đã đi (km)', number: true),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
        onPressed: _loading ? null : () async => _request(catalog: true),
        icon: const Icon(Icons.directions_car_outlined),
        label: const Text('Tra phiên bản theo đời xe'),
      ),
    ),
    if (_variants.isNotEmpty)
      DropdownButtonFormField<String>(
        key: ValueKey(_variants),
        initialValue: _variant ?? '',
        isExpanded: true,
        decoration: const InputDecoration(labelText: 'Phiên bản xe'),
        items: [
          const DropdownMenuItem(value: '', child: Text('Tất cả phiên bản')),
          for (final variant in _variants)
            DropdownMenuItem(value: variant, child: Text(variant)),
        ],
        onChanged: _loading
            ? null
            : (value) => setState(() {
                _variant = value;
                _result = null;
              }),
      ),
    if (_variants.isEmpty)
      Text(
        _savedVariant == null
            ? 'Phạm vi tra giá · Tất cả phiên bản'
            : 'Phiên bản trong hồ sơ sẽ được đối chiếu với Vucar.',
      ),
  ];

  List<Widget> _propertyFields() => [
    DropdownButtonFormField<String>(
      initialValue: _listingType,
      decoration: const InputDecoration(labelText: 'Loại bất động sản'),
      items: const [
        DropdownMenuItem(value: 'dat', child: Text('Đất nền')),
        DropdownMenuItem(value: 'nha', child: Text('Nhà ở')),
      ],
      onChanged: _loading
          ? null
          : (value) {
              if (value == null) return;
              setState(() {
                _listingType = value;
                _result = null;
              });
            },
    ),
    const SizedBox(height: 8),
    _field('district', 'Quận / huyện theo tin rao'),
    const SizedBox(height: 8),
    _field('ward', 'Phường / xã'),
    const SizedBox(height: 8),
    _field('street', 'Tên đường (tùy chọn)', required: false),
    const SizedBox(height: 8),
    _field('areaM2', 'Diện tích (m²)', number: true),
  ];
}

class _AppraisalResult extends StatelessWidget {
  const _AppraisalResult({required this.result, required this.onApply});
  final ReferenceValuation result;
  final VoidCallback onApply;

  @override
  Widget build(BuildContext context) {
    final format = PortfolioAmounts.formatVnd;
    final variant = result.identity['variant'] ?? '';
    final date = MaterialLocalizations.of(
      context,
    ).formatFullDate(result.fetchedAt.toLocal());
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${format(result.minimum)} – ${format(result.maximum)}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text('Nguồn ${result.source} · Tra cứu ngày $date'),
            if (result.kind == AssetKind.vehicle)
              Text(
                'Phạm vi · ${variant.isEmpty ? 'Tất cả phiên bản' : variant}',
              ),
            if (result.sampleCount > 0)
              Text(
                'Trung vị của ${result.sampleCount} tin rao sau khi quy về diện tích đã nhập.',
              )
            else
              const Text(
                'Ước tính của nguồn theo cấu hình xe. Giá giao dịch phụ thuộc kiểm định và người mua.',
              ),
            for (final sample in result.samples)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('${format(sample.price)} · ${sample.area} m²'),
                subtitle: Text(
                  MaterialLocalizations.of(
                    context,
                  ).formatFullDate(sample.observedAt.toLocal()),
                ),
                trailing: IconButton(
                  tooltip: 'Sao chép liên kết tin rao',
                  icon: const Icon(Icons.link),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: sample.url.toString()),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Đã sao chép liên kết.')),
                      );
                    }
                  },
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: onApply,
              child: Text('Dùng ${format(result.estimate)} làm giá tham khảo'),
            ),
          ],
        ),
      ),
    );
  }
}
