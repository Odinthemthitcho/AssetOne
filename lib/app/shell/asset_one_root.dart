import 'dart:async';

import 'package:flutter/material.dart';

import '../../features/assets/presentation/controllers/assets_controller.dart';
import '../../features/auth/data/local_auth.dart';
import '../../features/auth/presentation/pages/access_flow.dart';
import '../../features/auth/presentation/pages/delete_account_page.dart';
import '../di/app_dependencies.dart';
import 'portfolio_shell.dart';

class AssetOneRoot extends StatefulWidget {
  const AssetOneRoot({required this.dependencies, super.key});

  final AppDependencies dependencies;

  @override
  State<AssetOneRoot> createState() => _AssetOneRootState();
}

class _AssetOneRootState extends State<AssetOneRoot> {
  static const _introKey = 'intro.v1';
  static const _pendingErasureKey = 'account.erase.pending';

  LocalProfile? _profile;
  AssetsController? _assetsController;
  bool _loading = true;
  bool _seenIntro = false;
  bool _deleting = false;
  String? _error;

  AppDependencies get _deps => widget.dependencies;

  @override
  void initState() {
    super.initState();
    _deps.sessionExpired.addListener(_expired);
    _start();
  }

  void _expired() {
    if (!mounted || _deleting || _profile?.isGuest != false) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    _closeProfile();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Phiên đã hết hạn. Hãy đăng nhập lại.')),
    );
  }

  AssetsController? _createAssetsController(LocalProfile? profile) {
    // Guest profiles use the local portfolio only and do not call authenticated APIs.
    if (profile == null || profile.isGuest) return null;

    final controller = _deps.createAssetsController();
    unawaited(controller.load());
    return controller;
  }

  Future<void> _start() async {
    await _perform(() async {
      final seen = await _deps.storage.read(_introKey) == 'seen';
      var restored = await _deps.auth.restore();
      final pending = await _deps.storage.read(_pendingErasureKey);
      if (pending != null) {
        await _deps.portfolio.eraseProfile(pending);
        if (restored?.id == pending) {
          await _deps.auth.clearDeletedSession();
          restored = null;
        }
        await _deps.storage.delete(_pendingErasureKey);
      }

      if (restored != null) {
        await _deps.portfolio.open(restored.id);
      }

      final nextController = _createAssetsController(restored);
      if (!mounted) {
        nextController?.dispose();
        return;
      }

      _assetsController?.dispose();
      setState(() {
        _seenIntro = seen;
        _profile = restored;
        _assetsController = nextController;
      });
    });
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (!mounted) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await action();
    } catch (error, stackTrace) {
      debugPrint('========== ASSETONE ERROR ==========');
      debugPrint('Error: $error');
      debugPrintStack(stackTrace: stackTrace);

      if (mounted) {
        setState(() => _error = 'Không thể mở hoặc lưu dữ liệu AssetOne.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _finishIntro() => _perform(() async {
    await _deps.storage.write(_introKey, 'seen');
    if (mounted) setState(() => _seenIntro = true);
  });

  Future<void> _enter(LocalProfile profile, {bool local = false}) =>
      _perform(() async {
        await _deps.portfolio.open(
          profile.isGuest && (local || !_deps.config.useDemoData)
              ? 'guest-local'
              : profile.id,
          seedDemo: profile.isGuest && !local && _deps.config.useDemoData,
        );

        final nextController = _createAssetsController(profile);
        if (!mounted) {
          nextController?.dispose();
          return;
        }

        _assetsController?.dispose();
        setState(() {
          _profile = profile;
          _assetsController = nextController;
        });
      });

  Future<void> _openAccess(AccessMode mode) async {
    final profile = await Navigator.of(context).push<LocalProfile>(
      MaterialPageRoute(
        builder: (_) => AssetOneAccessPage(auth: _deps.auth, initialMode: mode),
      ),
    );

    if (profile != null && mounted) await _enter(profile);
  }

  Future<void> _signOut() => _perform(() async {
    final revoked = _profile?.isGuest == true || await _deps.auth.signOut();
    if (!mounted) return;
    _closeProfile();
    if (!revoked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Đã đăng xuất trên máy. Máy chủ chưa xác nhận thu hồi phiên.',
          ),
        ),
      );
    }
  });

  void _closeProfile() {
    _assetsController?.dispose();
    _assetsController = null;
    _deps.portfolio.close();
    setState(() => _profile = null);
  }

  Future<void> _openDeleteAccount() async {
    final profile = _profile;
    if (profile == null || profile.isGuest) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DeleteAccountPage(
          onDelete: (password) => _deleteAccount(profile.id, password),
        ),
      ),
    );
  }

  Future<void> _deleteAccount(String id, String password) async {
    _deleting = true;
    try {
      await _deps.auth.deleteAccount(password);
      await _eraseDeletedProfile(id);
    } finally {
      _deleting = false;
      if (!_deps.auth.hasSession) _expired();
    }
  }

  Future<void> _eraseDeletedProfile(String id) async {
    var message = 'Đã xóa tài khoản và sổ trên thiết bị.';
    try {
      await _deps.storage.write(_pendingErasureKey, id);
      await _deps.portfolio.eraseProfile(id);
      await _deps.auth.clearDeletedSession();
      await _deps.storage.delete(_pendingErasureKey);
    } catch (_) {
      message =
          'Đã xóa tài khoản trên máy chủ. Mở lại ứng dụng để kiểm tra sổ trên máy.';
    }
    if (!mounted) return;
    _closeProfile();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  void dispose() {
    _deps.sessionExpired.removeListener(_expired);
    _assetsController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: Brand()));
    }

    if (_error case final error?) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Brand(),
                const SizedBox(height: 24),
                Text(error, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(onPressed: _start, child: const Text('Thử lại')),
              ],
            ),
          ),
        ),
      );
    }

    if (_profile case final profile?) {
      return PortfolioShell(
        key: ValueKey(profile.id),
        store: _deps.portfolio,
        profile: profile,
        demo: _deps.portfolio.isDemo,
        assetsController: _assetsController,
        verificationApi: profile.isGuest ? null : _deps.apiClient,
        onSignOut: _signOut,
        onDeleteAccount: profile.isGuest ? null : _openDeleteAccount,
      );
    }

    return _seenIntro
        ? AssetOneWelcome(
            onLogin: () => _openAccess(AccessMode.login),
            onRegister: () => _openAccess(AccessMode.register),
            onExplore: () => _enter(LocalProfile.guest),
            onUseLocal: _deps.config.useDemoData
                ? () => _enter(LocalProfile.guest, local: true)
                : null,
          )
        : AssetOneIntro(onFinish: _finishIntro);
  }
}
