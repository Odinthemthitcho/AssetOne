import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/network/api_client.dart';
import '../portfolio/data/portfolio_store.dart';
import '../portfolio/domain/portfolio_models.dart';
import '../portfolio/domain/market_quote.dart';

Map<String, Object?> positionVerification(Position p) => {
  'id': p.id,
  'kind': p.kind.name,
  'name': p.name,
  'symbol': marketSymbolForPosition(p),
  'quantity': p.quantity, 'value': p.marketValue,
  // Do not transmit private document contents or metadata.
  'revision': sha256.convert(utf8.encode(jsonEncode(p.toJson()))).toString(),
};
Map<String, Object?> cashVerification(CashAccount a) => {
  'id': a.id,
  'kind': 'cashAccount',
  'name': a.name,
  'symbol': '',
  'quantity': '1',
  'value': a.balance,
  'revision': sha256.convert(utf8.encode(jsonEncode(a.toJson()))).toString(),
};

class VerificationCenterPage extends StatelessWidget {
  const VerificationCenterPage({
    super.key,
    required this.store,
    required this.api,
  });
  final PortfolioStore store;
  final ApiClient? api;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Trung tâm xác minh')),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Xác minh quyền sở hữu, tình trạng tài sản và giá trị thị trường là ba việc khác nhau. Giá tham khảo không chứng minh quyền sở hữu.',
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_balance_outlined),
              title: const Text('Liên kết ngân hàng'),
              subtitle: const Text('SePay OAuth · Chỉ đọc'),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(
                  builder: (_) => BankingConnectionPage(api: api),
                ),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.credit_card_outlined),
              title: const Text('Liên kết thẻ ngân hàng'),
              subtitle: const Text('Chưa có đối tác phát hành thẻ'),
              onTap: () => Navigator.push<void>(
                context,
                MaterialPageRoute(builder: (_) => const CardConnectionPage()),
              ),
            ),
          ),
          if (api == null)
            const Padding(
              padding: EdgeInsets.all(8),
              child: Text('Đăng nhập tài khoản thật để sử dụng API xác minh.'),
            ),
          const SizedBox(height: 12),
          Text(
            'Tài sản và khoản nợ (${store.positions.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (store.positions.isEmpty)
            const ListTile(title: Text('Chưa có tài sản')),
          for (final p in store.positions)
            Card(
              child: ListTile(
                leading: const Icon(Icons.shield_outlined),
                title: Text(p.name),
                subtitle: Text(p.kind.label),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AssetVerificationPage(
                      api: api,
                      asset: positionVerification(p),
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Text(
            'Tài khoản tiền (${store.accounts.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final a in store.accounts)
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet_outlined),
                title: Text(a.name),
                subtitle: Text(a.institution),
                onTap: () => Navigator.push<void>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => AssetVerificationPage(
                      api: api,
                      asset: cashVerification(a),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class AssetVerificationPage extends StatefulWidget {
  const AssetVerificationPage({
    super.key,
    required this.api,
    required this.asset,
  });
  final ApiClient? api;
  final Map<String, Object?> asset;
  @override
  State<AssetVerificationPage> createState() => _AssetVerificationPageState();
}

class _AssetVerificationPageState extends State<AssetVerificationPage> {
  Map<String, dynamic>? _result;
  List<dynamic> _evidence = [];
  String? _walletBalance;
  final _wallet = TextEditingController();
  @override
  void dispose() {
    _wallet.dispose();
    super.dispose();
  }

  String? _error;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    if (widget.api != null) _load(false);
  }

  Future<void> _load(bool check) async {
    if (_busy || widget.api == null) return;
    setState(() {
      _busy = true;
      _error = null;
      if (check) _result = null;
    });
    try {
      final response = await widget.api!.post(
        '/api/verification/${check ? 'check' : 'status'}',
        body: widget.asset,
      );
      final evidence = await widget.api!.post(
        '/api/verification/evidence/list',
        body: widget.asset,
      );
      if (mounted) {
        setState(() {
          final data = response['data'];
          _result = data is Map ? Map<String, dynamic>.from(data) : null;
          _evidence = (evidence['data'] as List?) ?? [];
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitEvidence() async {
    if (_busy || widget.api == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final digest = await const MethodChannel(
        'vn.assetone.assetone/storage',
      ).invokeMethod<String>('pickEvidence');
      if (digest == null || !mounted) return;
      await widget.api!.post(
        '/api/verification/evidence',
        body: {...widget.asset, 'digest': digest},
      );
      final evidence = await widget.api!.post(
        '/api/verification/evidence/list',
        body: widget.asset,
      );
      if (mounted) {
        setState(() => _evidence = (evidence['data'] as List?) ?? []);
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Không thể ghi nhận chứng từ: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _checkWallet() async {
    if (_busy || widget.api == null) return;
    setState(() {
      _busy = true;
      _error = null;
      _walletBalance = null;
    });
    try {
      final symbol = '${widget.asset['symbol']}'.toUpperCase();
      final r = await widget.api!.post(
        '/api/market/wallet-balance',
        body: {'symbol': symbol, 'address': _wallet.text.trim()},
      );
      final data = r['data'] as Map;
      if (mounted) {
        setState(
          () => _walletBalance =
              '${data['balance']} $symbol · ${data['network']} · ${data['checkedAt']} · ${data['source']}',
        );
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    final quote = r?['quote'];
    return Scaffold(
      appBar: AppBar(title: const Text('Xác minh tài sản')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '${widget.asset['name']}',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.person_outline),
                  title: Text('Quyền sở hữu'),
                  subtitle: Text('Chưa xác minh'),
                ),
                ListTile(
                  leading: Icon(Icons.fact_check_outlined),
                  title: Text('Tồn tại / tình trạng pháp lý'),
                  subtitle: Text('Chưa xác minh độc lập'),
                ),
              ],
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.price_check),
              title: const Text('Định giá'),
              subtitle: Text(
                r?['valuation'] == 'reference_quote'
                    ? 'Có báo giá tham khảo'
                    : 'Chưa có báo giá độc lập',
              ),
            ),
          ),
          if (quote is Map)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Nguồn: ${quote['source']}'),
                    Text('Ngày báo giá: ${quote['observedAt'] ?? 'Không có'}'),
                    Text('Đơn giá: ${quote['unitPrice']} VND'),
                    Text('Giá trị tham khảo: ${quote['value']} VND'),
                    const Text('Không tự động thay đổi sổ tài sản.'),
                  ],
                ),
              ),
            ),
          if (r != null) ...[
            Text('Hồ sơ cần đối chiếu: ${r['requiredEvidence']}'),
            const SizedBox(height: 8),
            Text('${r['message']}'),
            Text('Kiểm tra lúc: ${r['checkedAt']}'),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (_busy) const LinearProgressIndicator(),
          if (widget.api == null)
            const Text('Cần đăng nhập để kiểm tra qua máy chủ.'),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy || widget.api == null ? null : () => _load(true),
            icon: const Icon(Icons.verified_outlined),
            label: const Text('Kiểm tra nguồn dữ liệu'),
          ),
          OutlinedButton.icon(
            onPressed: _busy || widget.api == null ? null : _submitEvidence,
            icon: const Icon(Icons.attach_file),
            label: const Text('Ghi nhận mã băm chứng từ (Android)'),
          ),
          const Text(
            'Chỉ gửi SHA-256 của PDF/JPG/PNG tối đa 10 MB, không tải nội dung lên. Mã băm tự nộp không chứng minh giấy tờ thật.',
          ),
          for (final e in _evidence)
            if (e is Map)
              ListTile(
                leading: const Icon(Icons.description_outlined),
                title: const Text('Mã băm đã ghi nhận – chưa xác minh'),
                subtitle: Text('${e['digest']}\n${e['submittedAt']}'),
              ),
          if (widget.asset['kind'] == 'crypto' &&
              [
                'BTC',
                'ETH',
                'BNB',
                'SOL',
                'USDT',
                'USDC',
              ].contains('${widget.asset['symbol']}'.toUpperCase())) ...[
            const Divider(),
            const Text('Tra cứu số dư blockchain (USDT/USDC: ERC20)'),
            TextField(
              controller: _wallet,
              decoration: const InputDecoration(
                labelText: 'Địa chỉ ví công khai',
              ),
              autocorrect: false,
            ),
            OutlinedButton(
              onPressed: _busy || widget.api == null ? null : _checkWallet,
              child: const Text('Tra cứu Blockchain'),
            ),
            if (_walletBalance != null) Text(_walletBalance!),
            const Text(
              'Không nhập khóa riêng hoặc seed phrase. Số dư công khai không chứng minh quyền sở hữu ví.',
            ),
          ],
          const Text(
            'Chỉ kiểm tra dữ liệu được hỗ trợ. Cần cung cấp chứng từ cho tổ chức có thẩm quyền nếu muốn xác minh pháp lý.',
          ),
        ],
      ),
    );
  }
}

class BankingConnectionPage extends StatefulWidget {
  const BankingConnectionPage({super.key, required this.api});
  final ApiClient? api;
  @override
  State<BankingConnectionPage> createState() => _BankingConnectionPageState();
}

class _BankingConnectionPageState extends State<BankingConnectionPage> {
  bool _busy = false, _connected = false;
  String? _message;
  List<dynamic> _accounts = [];
  int _page = 1, _lastPage = 1;
  @override
  void initState() {
    super.initState();
    if (widget.api != null) _refresh();
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || widget.api == null) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } catch (e) {
      if (mounted) setState(() => _message = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refresh([int page = 1]) => _run(() async {
    final r = await widget.api!.get(
      '/api/banking/accounts',
      query: {'page': '$page'},
    );
    if (mounted) {
      setState(() {
        _connected = r['connected'] == true;
        _accounts = (r['data'] as List?) ?? [];
        _page = page;
        _lastPage = (r['lastPage'] as num?)?.toInt() ?? 1;
        _message = r['message']?.toString();
      });
    }
  });
  Future<void> _connect() => _run(() async {
    final r = await widget.api!.post('/api/banking/connect');
    final link = Uri.parse(r['authorizationUrl'] as String);
    if (link.scheme != 'https' || link.host != 'my.sepay.vn') {
      throw StateError('URL cấp quyền không hợp lệ');
    }
    if (!mounted) return;
    // Use a browser outside the app; no passwords or OTP are collected.
    try {
      await const MethodChannel(
        'vn.assetone.assetone/storage',
      ).invokeMethod<void>('openAuthorization', link.toString());
    } on PlatformException {
      await Clipboard.setData(ClipboardData(text: link.toString()));
      if (mounted) {
        setState(
          () => _message = 'Đã sao chép URL cấp quyền. Mở bằng trình duyệt.',
        );
      }
      return;
    } on MissingPluginException {
      await Clipboard.setData(ClipboardData(text: link.toString()));
      if (mounted) {
        setState(
          () => _message = 'Đã sao chép URL cấp quyền. Mở bằng trình duyệt.',
        );
      }
      return;
    }
    if (mounted) {
      setState(
        () => _message =
            'Sau khi cấp quyền trên trình duyệt, quay lại và chọn Làm mới.',
      );
    }
  });
  Future<void> _disconnect() => _run(() async {
    await widget.api!.delete('/api/banking/connection');
    if (mounted) {
      setState(() {
        _connected = false;
        _accounts = [];
        _message =
            'Đã xóa quyền truy cập được lưu tại AssetOne. Thu hồi quyền ứng dụng trong SePay nếu cần.';
      });
    }
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Liên kết ngân hàng')),
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Card(
          child: ListTile(
            leading: Icon(Icons.security),
            title: Text('SePay OAuth 2.0'),
            subtitle: Text(
              'Chỉ đọc danh sách tài khoản được cấp quyền. Không thu thập mật khẩu, OTP hoặc thực hiện chuyển tiền.',
            ),
          ),
        ),
        ListTile(
          title: Text(
            _connected
                ? 'Đã cấp quyền đọc tài khoản'
                : 'Chưa có kết nối đang hoạt động',
          ),
          subtitle: const Text(
            'Quyền truy cập không chứng minh người dùng là chủ sở hữu.',
          ),
        ),
        if (_message != null) Text(_message!),
        if (_busy) const LinearProgressIndicator(),
        if (widget.api == null) const Text('Hãy đăng nhập tài khoản thật.'),
        FilledButton.icon(
          onPressed: _busy || widget.api == null ? null : _connect,
          icon: const Icon(Icons.link),
          label: const Text('Cấp quyền qua SePay'),
        ),
        OutlinedButton.icon(
          onPressed: _busy || widget.api == null ? null : () => _refresh(),
          icon: const Icon(Icons.refresh),
          label: const Text('Làm mới'),
        ),
        OutlinedButton(
          onPressed: _busy || widget.api == null ? null : _disconnect,
          child: const Text('Hủy liên kết tại AssetOne'),
        ),
        for (final a in _accounts)
          if (a is Map)
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance),
                title: Text('${a['bank']}'),
                subtitle: Text(
                  '${a['maskedAccount']} · ${a['active'] == true ? 'Đang hoạt động' : 'Không hoạt động'}',
                ),
              ),
            ),
        if (_connected && _accounts.isEmpty)
          const Text('Không có tài khoản được cấp quyền.'),
        if (_lastPage > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _busy || _page <= 1
                    ? null
                    : () => _refresh(_page - 1),
                child: const Text('Trang trước'),
              ),
              Text('$_page / $_lastPage'),
              TextButton(
                onPressed: _busy || _page >= _lastPage
                    ? null
                    : () => _refresh(_page + 1),
                child: const Text('Trang sau'),
              ),
            ],
          ),
        const Text(
          'Danh sách chỉ đọc, không cộng vào số dư danh mục. SePay có thể yêu cầu đăng ký ứng dụng hoặc tài khoản phù hợp.',
        ),
      ],
    ),
  );
}

class CardConnectionPage extends StatelessWidget {
  const CardConnectionPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Liên kết thẻ')),
    body: const Padding(
      padding: EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.credit_card_outlined, size: 48),
          SizedBox(height: 12),
          Text(
            'Chưa có kết nối với ngân hàng phát hành.',
            style: TextStyle(fontSize: 20),
          ),
          SizedBox(height: 12),
          Text(
            'AssetOne không nhận số thẻ đầy đủ, CVV, PIN hoặc OTP. Để liên kết thẻ thật cần nhà cung cấp được cấp quyền, luồng xác thực do họ quản lý và API đọc thông tin thẻ. Chức năng này chưa khả dụng.',
          ),
        ],
      ),
    ),
  );
}
