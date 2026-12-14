import 'dart:convert';

import 'package:flutter/material.dart';

import '../../data/local_auth.dart';

/// Asks for a password and express confirmation before deleting an account.
class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({required this.onDelete, super.key});

  final Future<void> Function(String password) onDelete;

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _confirmed = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting || !_confirmed || _form.currentState?.validate() != true) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.onDelete(_password.text);
      if (mounted) Navigator.of(context).pop();
    } on AuthException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
        appBar: AppBar(title: const Text('Xóa tài khoản')),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const Text(
                    'AssetOne sẽ xóa tài khoản, danh mục trên máy chủ và sổ '
                    'trên thiết bị này. Các phiên trên thiết bị khác sẽ hết '
                    'hiệu lực. Hãy xuất dữ liệu bạn cần giữ trước khi xóa.',
                  ),
                  const SizedBox(height: 20),
                  Form(
                    key: _form,
                    child: TextFormField(
                      controller: _password,
                      enabled: !_submitting,
                      obscureText: true,
                      autofillHints: const [AutofillHints.password],
                      decoration: const InputDecoration(
                        labelText: 'Mật khẩu hiện tại',
                      ),
                      validator: (value) =>
                          value == null ||
                              value.isEmpty ||
                              utf8.encode(value).length > 72
                          ? 'Kiểm tra mật khẩu hiện tại.'
                          : null,
                      onFieldSubmitted: (_) async => _submit(),
                    ),
                  ),
                  CheckboxListTile(
                    title: const Text('Tôi xác nhận xóa vĩnh viễn.'),
                    contentPadding: EdgeInsets.zero,
                    value: _confirmed,
                    onChanged: _submitting
                        ? null
                        : (value) =>
                              setState(() => _confirmed = value ?? false),
                  ),
                  if (_error case final error?)
                    Semantics(
                      liveRegion: true,
                      child: Text(error, style: TextStyle(color: colors.error)),
                    ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: _confirmed && !_submitting ? _submit : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.error,
                      foregroundColor: colors.onError,
                    ),
                    child: Text(
                      _submitting ? 'Đang gửi yêu cầu…' : 'Xóa tài khoản',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
