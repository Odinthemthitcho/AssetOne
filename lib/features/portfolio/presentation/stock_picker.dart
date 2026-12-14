import 'package:flutter/material.dart';
import '../../../core/network/api_client.dart';

class StockChoice {
  const StockChoice(this.symbol, this.name, this.exchange);
  final String symbol;
  final String name;
  final String exchange;
}

// Small offline reference catalog, not a live or exhaustive exchange list.
const referenceStocks = <StockChoice>[
  StockChoice('ACB', 'Ngân hàng Á Châu', 'HOSE'),
  StockChoice('BID', 'Ngân hàng BIDV', 'HOSE'),
  StockChoice('CTG', 'VietinBank', 'HOSE'),
  StockChoice('FPT', 'CTCP FPT', 'HOSE'),
  StockChoice('GAS', 'PV GAS', 'HOSE'),
  StockChoice('GMD', 'Gemadept', 'HOSE'),
  StockChoice('HDB', 'HDBank', 'HOSE'),
  StockChoice('HPG', 'Tập đoàn Hòa Phát', 'HOSE'),
  StockChoice('MBB', 'Ngân hàng Quân đội', 'HOSE'),
  StockChoice('MSN', 'Tập đoàn Masan', 'HOSE'),
  StockChoice('MWG', 'Đầu tư Thế Giới Di Động', 'HOSE'),
  StockChoice('PLX', 'Petrolimex', 'HOSE'),
  StockChoice('REE', 'Cơ Điện Lạnh', 'HOSE'),
  StockChoice('SAB', 'Sabeco', 'HOSE'),
  StockChoice('SSI', 'CTCP Chứng khoán SSI', 'HOSE'),
  StockChoice('STB', 'Sacombank', 'HOSE'),
  StockChoice('TCB', 'Techcombank', 'HOSE'),
  StockChoice('VCB', 'Vietcombank', 'HOSE'),
  StockChoice('VHM', 'Vinhomes', 'HOSE'),
  StockChoice('VIC', 'Vingroup', 'HOSE'),
  StockChoice('VNM', 'Vinamilk', 'HOSE'),
  StockChoice('VPB', 'VPBank', 'HOSE'),
  StockChoice('PVS', 'Dịch vụ Kỹ thuật Dầu khí Việt Nam', 'HNX'),
  StockChoice('SHS', 'Chứng khoán Sài Gòn - Hà Nội', 'HNX'),
  StockChoice('ACV', 'Tổng công ty Cảng hàng không Việt Nam', 'UPCoM'),
  StockChoice('VGI', 'Viettel Global', 'UPCoM'),
];

class StockPickerPage extends StatefulWidget {
  const StockPickerPage({super.key, this.api});
  final ApiClient? api;
  @override
  State<StockPickerPage> createState() => _StockPickerPageState();
}

class _StockPickerPageState extends State<StockPickerPage> {
  List<StockChoice> _stocks = referenceStocks;
  String _query = '';
  String _board = 'Tất cả';
  bool _loading = false;
  String _source = 'Danh mục tham khảo có sẵn (không phải dữ liệu trực tiếp).';
  @override
  void initState() {
    super.initState();
    if (widget.api != null) _load();
  }

  Future<void> _load() async {
    if (_loading || widget.api == null) return;
    setState(() => _loading = true);
    try {
      final response = await widget.api!.get('/api/market/stocks');
      final data = response['data'];
      if (data is! List) throw const FormatException('Invalid stock list');
      final stocks = <StockChoice>[];
      for (final row in data) {
        if (row is Map &&
            row['symbol'] is String &&
            row['name'] is String &&
            row['exchange'] is String) {
          stocks.add(
            StockChoice(
              row['symbol'] as String,
              row['name'] as String,
              row['exchange'] as String,
            ),
          );
        }
      }
      if (stocks.isEmpty) throw const FormatException('Empty stock list');
      if (mounted) {
        setState(() {
          _stocks = stocks;
          _source =
              'SSI FastConnect · ${stocks.length} mã · ${response['observedAt'] ?? ''}';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _stocks = referenceStocks;
          _source =
              'Không tải được SSI. Đang dùng danh mục tham khảo có sẵn; kiểm tra cấu hình API.';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _manual() async {
    final choice = await showDialog<StockChoice>(
      context: context,
      builder: (_) => const _ManualStockDialog(),
    );
    if (mounted && choice != null) Navigator.pop(context, choice);
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final visible = _stocks
        .where(
          (s) =>
              (_board == 'Tất cả' || s.exchange == _board) &&
              (s.symbol.toLowerCase().contains(query) ||
                  s.name.toLowerCase().contains(query)),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Chọn cổ phiếu'),
        actions: [
          IconButton(
            onPressed: _loading || widget.api == null ? null : _load,
            icon: const Icon(Icons.refresh),
            tooltip: 'Tải lại danh mục',
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
                  labelText: 'Tìm mã hoặc tên công ty',
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
            ),
            Wrap(
              spacing: 6,
              children: [
                for (final board in ['Tất cả', 'HOSE', 'HNX', 'UPCoM'])
                  ChoiceChip(
                    label: Text(board),
                    selected: _board == board,
                    onSelected: (_) => setState(() => _board = board),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                _source,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            if (_loading) const LinearProgressIndicator(),
            TextButton(
              onPressed: _manual,
              child: const Text('Không tìm thấy mã? Nhập theo sao kê'),
            ),
            Expanded(
              child: visible.isEmpty
                  ? const Center(child: Text('Không tìm thấy mã phù hợp.'))
                  : ListView.builder(
                      itemCount: visible.length,
                      itemBuilder: (context, index) {
                        final stock = visible[index];
                        return ListTile(
                          leading: const Icon(Icons.candlestick_chart_outlined),
                          title: Text(stock.symbol),
                          subtitle: Text('${stock.name} · ${stock.exchange}'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => Navigator.pop(context, stock),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ManualStockDialog extends StatefulWidget {
  const _ManualStockDialog();
  @override
  State<_ManualStockDialog> createState() => _ManualStockDialogState();
}

class _ManualStockDialogState extends State<_ManualStockDialog> {
  final keyForm = GlobalKey<FormState>();
  final code = TextEditingController();
  final name = TextEditingController();
  String board = 'HOSE';
  @override
  void dispose() {
    code.dispose();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Nhập mã ngoài danh mục'),
    scrollable: true,
    content: Form(
      key: keyForm,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Thông tin tự khai theo sao kê, chưa xác minh.'),
          TextFormField(
            controller: code,
            decoration: const InputDecoration(labelText: 'Mã cổ phiếu'),
            textCapitalization: TextCapitalization.characters,
            validator: (v) =>
                RegExp(
                  r'^[A-Z0-9]{2,12}$',
                ).hasMatch((v ?? '').trim().toUpperCase())
                ? null
                : 'Nhập mã hợp lệ',
          ),
          TextFormField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Tên công ty'),
            validator: (v) =>
                (v ?? '').trim().isEmpty ? 'Nhập tên công ty' : null,
          ),
          DropdownButtonFormField<String>(
            initialValue: board,
            decoration: const InputDecoration(labelText: 'Sàn'),
            items: [
              for (final b in ['HOSE', 'HNX', 'UPCoM', 'Khác'])
                DropdownMenuItem(value: b, child: Text(b)),
            ],
            onChanged: (v) => setState(() => board = v!),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (keyForm.currentState!.validate()) {
            Navigator.pop(
              context,
              StockChoice(
                code.text.trim().toUpperCase(),
                name.text.trim(),
                board,
              ),
            );
          }
        },
        child: const Text('Sử dụng'),
      ),
    ],
  );
}
