import 'package:flutter/material.dart';
import '../../core/network/api_client.dart';
import '../../core/network/api_exception.dart';
import '../portfolio/data/portfolio_store.dart';
import '../portfolio/domain/portfolio_models.dart';

class BackupPage extends StatefulWidget {
  const BackupPage({super.key, required this.store, required this.api});
  final PortfolioStore store;
  final ApiClient api;
  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _working = false;
  String? _error;
  int? _revision;
  String _date = '';
  Map<String, dynamic>? _remote;
  Map<String, dynamic>? _previous;
  PortfolioStore get store => widget.store;
  @override
  void initState() {
    super.initState();
    _run(_load);
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_working) return;
    setState(() {
      _working = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      _error = e.message;
      if (e.statusCode == 409) {
        _revision = null;
        _remote = null;
      }
    } on PortfolioException catch (e) {
      _error = e.message;
    } catch (_) {
      _error = 'Không thể đọc hoặc lưu dữ liệu. Hãy thử lại.';
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<void> _load() async {
    _revision = null;
    _remote = null;
    _previous = await store.previousDocument();
    if (!mounted) return;
    final r = await widget.api.get('/api/portfolio');
    final rev = r['revision'] as int;
    if (rev > 0) {
      final doc = r['portfolio'] as Map<String, dynamic>;
      store.validateBackup(doc);
      _date = DateTime.parse(
        r['savedAt'] as String,
      ).toLocal().toString().substring(0, 16);
      _remote = doc;
    }
    _revision = rev;
  }

  String _counts(Map doc) =>
      '${doc["accounts"].length} tài khoản · ${doc["positions"].length} hồ sơ · ${doc["entries"].length} giao dịch';
  Future<bool> _confirm(String title, String body) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> _save() async {
    final doc = store.backupDocument();
    final expected = store.revisionToken;
    if (!await _confirm(
          'Sao lưu lên máy chủ?',
          '${_counts(doc)}. Bản này sẽ thay thế bản trên máy chủ. Ghi chú và thông tin tài sản cũng sẽ được gửi đi.',
        ) ||
        !mounted) {
      return;
    }
    if (!identical(expected, store.revisionToken)) {
      throw const PortfolioException('Sổ vừa thay đổi. Hãy thử lại.');
    }
    final result = await widget.api.post(
      '/api/portfolio',
      body: {'revision': _revision, 'portfolio': doc},
    );
    _revision = result['revision'] as int;
    _date = DateTime.parse(
      result['savedAt'] as String,
    ).toLocal().toString().substring(0, 16);
    _remote = doc;
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã sao lưu.')));
    }
  }

  Future<void> _restore(Map<String, dynamic> doc) async {
    final expected = store.revisionToken;
    if (!await _confirm(
          'Thay sổ trên thiết bị?',
          '${_counts(doc)}. Sổ hiện tại sẽ được giữ lại một bản để hoàn tác. Hai sổ không được cộng gộp.',
        ) ||
        !mounted) {
      return;
    }
    await store.restoreDocument(doc, expected: expected);
    _previous = await store.previousDocument();
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Đã khôi phục danh mục.')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Sao lưu danh mục'),
      actions: [
        IconButton(
          tooltip: 'Tải lại',
          onPressed: _working ? null : () => _run(_load),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final blocked = store.busy || _working;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_working) const LinearProgressIndicator(),
            Card(
              child: ListTile(
                leading: const Icon(Icons.phone_android),
                title: const Text('Trên thiết bị'),
                subtitle: Text(
                  '${store.accounts.length} tài khoản · ${store.positions.length} hồ sơ · ${store.activity.length} giao dịch',
                ),
              ),
            ),
            Card(
              child: ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: Text(
                  _remote == null ? 'Trên máy chủ' : 'Bản $_revision · $_date',
                ),
                subtitle: Text(
                  _remote != null
                      ? _counts(_remote!)
                      : _revision == 0
                      ? 'Chưa có bản sao lưu'
                      : 'Chưa tải được bản sao lưu',
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            FilledButton.icon(
              onPressed: blocked || _revision == null
                  ? null
                  : () => _run(_save),
              icon: const Icon(Icons.cloud_upload_outlined),
              label: const Text('Sao lưu ngay'),
            ),
            if (_remote != null)
              OutlinedButton.icon(
                onPressed: blocked
                    ? null
                    : () => _run(() => _restore(_remote!)),
                icon: const Icon(Icons.restore),
                label: const Text('Khôi phục từ máy chủ'),
              ),
            if (_previous != null)
              TextButton(
                onPressed: blocked
                    ? null
                    : () => _run(() => _restore(_previous!)),
                child: const Text('Quay lại sổ trước khi khôi phục'),
              ),
            const SizedBox(height: 16),
            const Text(
              'Sao lưu thủ công gồm tài khoản, tài sản, khoản nợ, giao dịch, ngân sách và lịch sử tổng tài sản. Không bao gồm tệp chứng từ, bộ nhớ đệm giá hoặc tài sản đã lưu riêng trong bảng của máy chủ.',
            ),
          ],
        );
      },
    ),
  );
}
