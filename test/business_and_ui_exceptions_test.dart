import 'dart:convert';
import 'dart:io';

import 'package:assetone/app/app.dart';
import 'package:assetone/app/di/app_dependencies.dart';
import 'package:assetone/core/attachments/local_documents.dart';
import 'package:assetone/core/config/app_config.dart';
import 'package:assetone/core/network/http_api_client.dart';
import 'package:assetone/core/storage/local_storage.dart';
import 'package:assetone/core/storage/secure_token_storage.dart';
import 'package:assetone/features/accounts/presentation/pages/cash_accounts_page.dart';
import 'package:assetone/features/auth/data/api_auth.dart';
import 'package:assetone/features/auth/presentation/pages/access_flow.dart';
import 'package:assetone/features/overview/backup_page.dart';
import 'package:assetone/features/portfolio/data/portfolio_store.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, Object?> _mockSessionPayload({
  String userId = '11111111-1111-4111-8111-111111111111',
  String fullName = 'Phung Van Thuong',
  String email = 'thuong@assetone.vn',
}) {
  final now = DateTime.now().toUtc();
  final claims = base64Url.encode(
    utf8.encode(
      jsonEncode({
        'sub': userId,
        'sid': '22222222-2222-4222-8222-222222222222',
        'email': email,
        'exp':
            now.add(const Duration(minutes: 15)).millisecondsSinceEpoch ~/ 1000,
      }),
    ),
  );
  return {
    'data': {
      'user': {'userId': userId, 'fullName': fullName, 'email': email},
      'accessToken': 'hdr.$claims.sig',
      'refreshToken': List.filled(64, 'f').join(),
      'refreshExpiresAt': now.add(const Duration(days: 30)).toIso8601String(),
    },
  };
}

Widget _accessHost(ApiAuth auth, AccessMode mode) => MaterialApp(
  key: UniqueKey(),
  home: Builder(
    builder: (context) => Scaffold(
      body: Center(
        child: FilledButton(
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => AssetOneAccessPage(auth: auth, initialMode: mode),
            ),
          ),
          child: const Text('OPEN_AUTH'),
        ),
      ),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TC-FN-13..15 & TC-EX-11..14: Auth UI Flows & Validation', () {
    testWidgets(
      'TC-FN-13 Register, TC-FN-14 Login, TC-FN-15 Forgot Password & Reset on UI',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        final registeredEmails = <String>{};
        final api = HttpApiClient(
          baseUrl: 'http://10.0.2.2:3001',
          client: MockClient((req) async {
            final body = req.body.isEmpty
                ? <String, dynamic>{}
                : jsonDecode(req.body) as Map<String, dynamic>;
            switch (req.url.path) {
              case '/api/auth/register':
                final email = (body['email'] as String).toLowerCase();
                registeredEmails.add(email);
                return http.Response(
                  jsonEncode(
                    _mockSessionPayload(
                      fullName: body['fullName'] as String,
                      email: email,
                    ),
                  ),
                  201,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
              case '/api/auth/login':
                final email = (body['email'] as String).toLowerCase();
                if (!registeredEmails.contains(email) ||
                    body['password'] != 'NewPass@2026') {
                  return http.Response(
                    jsonEncode({'message': 'Email hoặc mật khẩu không đúng.'}),
                    401,
                    headers: {
                      'content-type': 'application/json; charset=utf-8',
                    },
                  );
                }
                return http.Response(
                  jsonEncode(_mockSessionPayload(email: email)),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
              case '/api/auth/reset/request':
                return http.Response(
                  jsonEncode({'challengeId': 'challenge-001'}),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
              case '/api/auth/reset/verify':
                return http.Response(
                  jsonEncode({'ticket': 'ticket-one-time-001'}),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
              case '/api/auth/reset/confirm':
                return http.Response(
                  jsonEncode({'status': 'ok'}),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
            }
            return http.Response('{}', 404);
          }),
        );
        addTearDown(api.close);

        final auth = ApiAuth(
          apiClient: api,
          tokenStorage: SecureTokenStorage(),
          profileStorage: MemoryStorage(),
        );

        // TC-FN-13: Register account via UI
        await tester.pumpWidget(_accessHost(auth, AccessMode.register));
        await tester.tap(find.text('OPEN_AUTH'));
        await tester.pumpAndSettle();

        final regFields = find.byType(TextFormField);
        await tester.enterText(regFields.at(0), 'Phùng Văn Thương');
        await tester.enterText(regFields.at(1), 'thuong@assetone.vn');
        await tester.enterText(regFields.at(2), 'AssetOne@2026');
        await tester.enterText(regFields.at(3), 'AssetOne@2026');
        await tester.ensureVisible(find.text('Tạo tài khoản'));
        await tester.tap(find.text('Tạo tài khoản'));
        await tester.pumpAndSettle();
        expect(auth.hasSession, isTrue);

        // TC-FN-15: Forgot password -> receive challenge -> verify 6-digit code -> set new password
        await tester.pumpWidget(_accessHost(auth, AccessMode.forgot));
        await tester.tap(find.text('OPEN_AUTH'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byType(TextFormField).first,
          'thuong@assetone.vn',
        );
        await tester.tap(find.text('Tiếp theo'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Mã xác nhận'), findsWidgets);

        await tester.enterText(find.byType(TextFormField).first, '123456');
        await tester.tap(find.text('Xác nhận'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 250));
        expect(find.text('Đặt lại mật khẩu'), findsOneWidget);

        final resetFields = find.byType(TextFormField);
        await tester.enterText(resetFields.at(0), 'NewPass@2026');
        await tester.enterText(resetFields.at(1), 'NewPass@2026');
        await tester.ensureVisible(find.text('Lưu mật khẩu'));
        await tester.tap(find.text('Lưu mật khẩu'));
        await tester.pumpAndSettle();
        expect(
          find.text('Đã đổi mật khẩu. Hãy đăng nhập lại.'),
          findsOneWidget,
        );

        // TC-FN-14: Login with the newly reset password
        await tester.enterText(
          find.byType(TextFormField).at(1),
          'NewPass@2026',
        );
        await tester.ensureVisible(
          find.widgetWithText(FilledButton, 'Đăng nhập'),
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
        await tester.pumpAndSettle();
        expect(auth.hasSession, isTrue);
      },
    );

    testWidgets(
      'TC-EX-11 Wrong password, TC-EX-12 Duplicate email, TC-EX-13 Invalid email, TC-EX-14 Empty required fields',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        final api = HttpApiClient(
          baseUrl: 'http://10.0.2.2:3001',
          client: MockClient((req) async {
            if (req.url.path == '/api/auth/login') {
              return http.Response(
                jsonEncode({'message': 'Email hoặc mật khẩu không đúng.'}),
                401,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }
            if (req.url.path == '/api/auth/register') {
              return http.Response(
                jsonEncode({'message': 'Email đã được đăng ký.'}),
                409,
                headers: {'content-type': 'application/json; charset=utf-8'},
              );
            }
            return http.Response('{}', 404);
          }),
        );
        addTearDown(api.close);

        final auth = ApiAuth(
          apiClient: api,
          tokenStorage: SecureTokenStorage(),
          profileStorage: MemoryStorage(),
        );

        // TC-EX-14 (empty fields) & TC-EX-13 (invalid email) on Login page
        await tester.pumpWidget(_accessHost(auth, AccessMode.login));
        await tester.tap(find.text('OPEN_AUTH'));
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
        await tester.pumpAndSettle();
        expect(find.text('Nhập email hợp lệ.'), findsOneWidget);
        expect(find.text('Nhập mật khẩu.'), findsOneWidget);

        final loginFields = find.byType(TextFormField);
        await tester.enterText(loginFields.at(0), 'khong-phai-email');
        await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
        await tester.pumpAndSettle();
        expect(find.text('Nhập email hợp lệ.'), findsOneWidget);

        // TC-EX-11: Wrong password displays server error message
        await tester.enterText(loginFields.at(0), 'thuong@assetone.vn');
        await tester.enterText(loginFields.at(1), 'SaiMatKhau123');
        await tester.tap(find.widgetWithText(FilledButton, 'Đăng nhập'));
        await tester.pumpAndSettle();
        expect(find.text('Email hoặc mật khẩu không đúng.'), findsOneWidget);

        // TC-EX-12: Duplicate email on Register page
        await tester.pumpWidget(_accessHost(auth, AccessMode.register));
        await tester.tap(find.text('OPEN_AUTH'));
        await tester.pumpAndSettle();

        final regFields = find.byType(TextFormField);
        await tester.enterText(regFields.at(0), 'Người dùng Trùng');
        await tester.enterText(regFields.at(1), 'thuong@assetone.vn');
        await tester.enterText(regFields.at(2), 'Password@123');
        await tester.enterText(regFields.at(3), 'Password@123');
        await tester.ensureVisible(find.text('Tạo tài khoản'));
        await tester.tap(find.text('Tạo tài khoản'));
        await tester.pumpAndSettle();
        expect(find.text('Email đã được đăng ký.'), findsOneWidget);
      },
    );
  });

  group(
    'TC-FN-07 & TC-FN-16..24: Core Asset Operations & Before/After Reconciliation',
    () {
      test(
        'TC-FN-16 Stock, TC-FN-17 Gold, TC-FN-18 RealEstate 50%, TC-FN-19 Loan, TC-FN-20 Debt Pay, TC-FN-21 Edit/Trade, TC-FN-22 Delete',
        () async {
          final store = PortfolioStore(MemoryStorage());
          addTearDown(store.dispose);
          await store.open('qa-core-assets');
          await store.createAccount(name: 'Ví chính', openingBalance: 50000000);
          final walletId = store.accounts.single.id;

          expect(store.totals.cash, 50000000);
          expect(store.totals.netWorth, 50000000);

          // TC-FN-16: Thêm cổ phiếu — 100 CP × 25.000 ₫ = 2.500.000 ₫
          final stockVal = PortfolioAmounts.product('100', '25000');
          expect(stockVal, 2500000);
          await store.createPosition(
            kind: AssetKind.stock,
            name: 'Cổ phiếu FPT',
            symbol: 'FPT',
            quantity: '100',
            cost: stockVal,
            marketValue: stockVal,
          );
          expect(
            store.positions.firstWhere((p) => p.symbol == 'FPT').marketValue,
            2500000,
          );

          // TC-FN-17: Thêm vàng — 2 lượng × 90.000.000 ₫ = 180.000.000 ₫
          final goldVal = PortfolioAmounts.product('2', '90000000');
          expect(goldVal, 180000000);
          await store.createPosition(
            kind: AssetKind.metal,
            name: 'Vàng miếng SJC',
            symbol: 'SJC-LUONG',
            quantity: '2',
            cost: goldVal,
            marketValue: goldVal,
          );
          expect(
            store.positions
                .firstWhere((p) => p.kind == AssetKind.metal)
                .marketValue,
            180000000,
          );

          // TC-FN-18: Thêm bất động sản — Giá trị toàn bộ 2 tỷ, sở hữu 50% -> Giá trị sở hữu 1 tỷ
          await store.createPosition(
            kind: AssetKind.realEstate,
            name: 'Đất nền Thủ Đức',
            cost: 2000000000,
            marketValue: 2000000000,
            details: {'ownershipPercent': '50'},
          );
          expect(
            store.positions
                .firstWhere((p) => p.kind == AssetKind.realEstate)
                .marketValue,
            1000000000,
          );

          // TC-FN-19: Thêm khoản vay — Vay 100.000.000 ₫ -> Dư nợ tăng 100.000.000 ₫
          await store.createPosition(
            kind: AssetKind.debt,
            name: 'Vay mua nhà',
            cost: 100000000,
            marketValue: 100000000,
          );
          expect(store.totals.debts, 100000000);

          // TC-FN-20: Trả nợ gốc — Trả 10.000.000 ₫ -> Dư nợ còn 90.000.000 ₫
          final debtId = store.positions
              .firstWhere((p) => p.kind == AssetKind.debt)
              .id;
          await store.payDebt(
            positionId: debtId,
            principal: 10000000,
            accountId: walletId,
          );
          expect(store.totals.debts, 90000000);
          expect(store.totals.cash, 40000000);

          // TC-FN-21: Chỉnh sửa / mua thêm 50 cổ phiếu FPT giá 25.000 ₫ -> 150 CP = 3.750.000 ₫
          final stockId = store.positions
              .firstWhere((p) => p.symbol == 'FPT')
              .id;
          await store.trade(
            positionId: stockId,
            buy: true,
            quantity: '50',
            unitPrice: '25000',
          );
          final updatedStock = store.positions.firstWhere(
            (p) => p.id == stockId,
          );
          expect(updatedStock.quantity, '150');
          expect(updatedStock.marketValue, 3750000);

          // TC-FN-22: Xóa tài sản (Vàng SJC 180.000.000 ₫) -> biến mất, tổng tài sản giảm đúng 180.000.000 ₫
          final assetsBeforeDelete = store.totals.assets;
          final goldId = store.positions
              .firstWhere((p) => p.kind == AssetKind.metal)
              .id;
          await store.deletePosition(positionId: goldId);
          expect(store.positions.any((p) => p.id == goldId), isFalse);
          expect(store.totals.assets, assetsBeforeDelete - 180000000);
        },
      );

      test(
        'TC-FN-07 Before/After Cash Transfer Reconciliation (5.000.000 / 47.550.000 -> 4.980.000 / 47.570.000)',
        () async {
          final store = PortfolioStore(MemoryStorage());
          addTearDown(store.dispose);
          await store.open('qa-transfer');
          await store.createAccount(
            name: 'Ví cá nhân',
            type: 'Tiền mặt',
            openingBalance: 5000000,
          );
          await store.createAccount(
            name: 'Tài khoản thanh toán',
            type: 'Ngân hàng',
            institution: 'Vietcombank',
            openingBalance: 47550000,
            primary: true,
          );

          final personalWallet = store.accounts.firstWhere(
            (a) => a.name == 'Ví cá nhân',
          );
          final checkingAccount = store.accounts.firstWhere(
            (a) => a.name == 'Tài khoản thanh toán',
          );
          final now = DateTime.now();

          // BEFORE TRANSFER
          expect(
            store.accounts.firstWhere((a) => a.id == personalWallet.id).balance,
            5000000,
          );
          expect(
            store.accounts
                .firstWhere((a) => a.id == checkingAccount.id)
                .balance,
            47550000,
          );
          expect(store.totals.cash, 52550000);
          expect(store.planFor(now).spent, 0);

          // ACTION: Chuyển 20.000 ₫ từ Ví cá nhân sang Tài khoản thanh toán
          await store.transfer(
            fromId: personalWallet.id,
            toId: checkingAccount.id,
            amount: 20000,
            note: 'Chuyển nội bộ kiểm thử đối chiếu',
          );

          // AFTER TRANSFER
          expect(
            store.accounts.firstWhere((a) => a.id == personalWallet.id).balance,
            4980000,
          );
          expect(
            store.accounts
                .firstWhere((a) => a.id == checkingAccount.id)
                .balance,
            47570000,
          );
          expect(store.totals.cash, 52550000);
          expect(store.planFor(now).spent, 0);
        },
      );

      testWidgets(
        'TC-FN-23 Cloud Backup & TC-FN-24 Cloud Restore on BackupPage UI',
        (tester) async {
          final store = PortfolioStore(MemoryStorage());
          addTearDown(store.dispose);
          await store.open('qa-backup');
          await store.createAccount(
            name: 'Ví sao lưu',
            openingBalance: 15000000,
          );
          await store.createPosition(
            kind: AssetKind.stock,
            name: 'FPT',
            symbol: 'FPT',
            quantity: '100',
            cost: 2500000,
            marketValue: 2500000,
          );

          Map<String, dynamic>? savedCloudDoc;
          var cloudRevision = 0;
          final savedAt = DateTime.utc(2026, 12, 14, 10, 0).toIso8601String();

          final api = HttpApiClient(
            baseUrl: 'http://10.0.2.2:3001',
            accessTokenProvider: () async => 'valid-jwt',
            client: MockClient((req) async {
              if (req.url.path == '/api/portfolio' && req.method == 'GET') {
                return http.Response(
                  jsonEncode(
                    cloudRevision == 0
                        ? {'revision': 0}
                        : {
                            'revision': cloudRevision,
                            'savedAt': savedAt,
                            'portfolio': savedCloudDoc,
                          },
                  ),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
              }
              if (req.url.path == '/api/portfolio' && req.method == 'POST') {
                final body = jsonDecode(req.body) as Map<String, dynamic>;
                savedCloudDoc = body['portfolio'] as Map<String, dynamic>;
                cloudRevision = (body['revision'] as int) + 1;
                return http.Response(
                  jsonEncode({'revision': cloudRevision, 'savedAt': savedAt}),
                  200,
                  headers: {'content-type': 'application/json; charset=utf-8'},
                );
              }
              return http.Response('{}', 404);
            }),
          );
          addTearDown(api.close);

          await tester.pumpWidget(
            MaterialApp(
              home: BackupPage(store: store, api: api),
            ),
          );
          await tester.pumpAndSettle();

          // TC-FN-23: Sao lưu lên máy chủ (LinearProgressIndicator spins while dialog is open)
          await tester.tap(find.text('Sao lưu ngay'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(find.text('Xác nhận'));
          await tester.pumpAndSettle();
          expect(cloudRevision, 1);
          expect(find.text('Đã sao lưu.'), findsOneWidget);

          // Dismiss snackbar timer cleanly
          await tester.pump(const Duration(seconds: 5));
          await tester.pumpAndSettle();

          // Xóa tài sản trên máy rồi Khôi phục từ đám mây (TC-FN-24)
          await store.deletePosition(positionId: store.positions.single.id);
          await tester.pumpAndSettle();
          expect(store.positions, isEmpty);

          await tester.ensureVisible(find.text('Khôi phục từ máy chủ'));
          await tester.tap(find.text('Khôi phục từ máy chủ'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          await tester.tap(find.text('Xác nhận'));
          await tester.pumpAndSettle();
          expect(store.positions.single.symbol, 'FPT');
          expect(store.totals.netWorth, 17500000);
        },
      );
    },
  );

  group('TC-EX-15..20: UI & Device Runtime Exception Handling', () {
    test(
      'TC-EX-15 Rejects negative asset quantity and negative values safely',
      () async {
        final store = PortfolioStore(MemoryStorage());
        addTearDown(store.dispose);
        await store.open('qa-neg');
        await expectLater(
          store.createPosition(
            kind: AssetKind.stock,
            name: 'FPT',
            symbol: 'FPT',
            quantity: '-10',
            cost: 250000,
            marketValue: 250000,
          ),
          throwsA(isA<PortfolioException>()),
        );
        expect(store.positions, isEmpty);
      },
    );

    testWidgets(
      'TC-EX-16 Transfer exceeding account balance shows error on CashAccountsPage',
      (tester) async {
        final store = PortfolioStore(MemoryStorage());
        addTearDown(store.dispose);
        await store.open('qa-overdraft-ui');
        await store.createAccount(
          name: 'Ví cá nhân',
          openingBalance: 5000000,
          primary: true,
        );
        await store.createAccount(
          name: 'Tài khoản thanh toán',
          openingBalance: 10000000,
        );

        await tester.pumpWidget(
          MaterialApp(home: CashAccountsPage(store: store)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chuyển tiền'));
        await tester.pumpAndSettle();

        await tester.enterText(find.byType(TextFormField).first, '60000000');
        await tester.tap(find.text('Lưu'));
        await tester.pumpAndSettle();

        expect(store.accounts.first.balance, 5000000);
        // Form did not pop and remained on Chuyển tiền page showing error
        expect(find.text('Chuyển tiền'), findsOneWidget);
      },
    );

    testWidgets(
      'TC-EX-17 Offline SocketException & TC-EX-18 API Server 503 preserve local data without crashing',
      (tester) async {
        final store = PortfolioStore(MemoryStorage());
        addTearDown(store.dispose);
        await store.open('qa-offline');
        await store.createAccount(name: 'Ví cục bộ', openingBalance: 9500000);

        var simulateOffline = true;
        final api = HttpApiClient(
          baseUrl: 'http://10.0.2.2:3001',
          accessTokenProvider: () async => 'token',
          client: MockClient((req) async {
            if (simulateOffline) {
              throw const SocketException('Network unreachable');
            }
            return http.Response(
              jsonEncode({'message': 'Máy chủ bảo trì tạm thời.'}),
              503,
              headers: {'content-type': 'application/json; charset=utf-8'},
            );
          }),
        );
        addTearDown(api.close);

        // TC-EX-17: Mất kết nối Internet
        await tester.pumpWidget(
          MaterialApp(
            home: BackupPage(store: store, api: api),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(store.totals.cash, 9500000);

        // TC-EX-18: Máy chủ API trả 503 ngừng hoạt động
        simulateOffline = false;
        await tester.tap(find.byTooltip('Tải lại'));
        await tester.pumpAndSettle();
        expect(find.text('Máy chủ bảo trì tạm thời.'), findsOneWidget);
        expect(store.totals.cash, 9500000);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'TC-EX-19 Session expired triggers graceful logout and prompts re-login',
      (tester) async {
        FlutterSecureStorage.setMockInitialValues({});
        final storage = MemoryStorage();
        await storage.write('intro.v1', 'seen');
        final tokens = SecureTokenStorage();
        final sessionData =
            _mockSessionPayload()['data']! as Map<String, Object?>;
        await tokens.saveSession(jsonEncode(sessionData));

        final deps = AppDependencies(
          const AppConfig(environment: 'test', useDemoData: true),
          storage: storage,
        );
        addTearDown(deps.dispose);

        await tester.pumpWidget(AssetOneApp(dependencies: deps));
        await tester.pumpAndSettle();

        deps.sessionExpired.value++;
        await tester.pumpAndSettle();

        expect(
          find.text('Phiên đã hết hạn. Hãy đăng nhập lại.'),
          findsOneWidget,
        );
        expect(find.text('Đăng nhập'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'TC-EX-20 User denies or cancels file access permission on LocalDocuments',
      () async {
        const channel = MethodChannel('vn.assetone.assetone/documents');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

        messenger.setMockMethodCallHandler(channel, (call) async => null);
        expect(await LocalDocuments.pick(maxBytes: 5 * 1024 * 1024), isNull);

        messenger.setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(
            code: 'permission_denied',
            message: 'Người dùng đã từ chối quyền truy cập tệp.',
          );
        });
        await expectLater(
          LocalDocuments.pick(maxBytes: 5 * 1024 * 1024),
          throwsA(
            isA<LocalDocumentException>().having(
              (e) => e.message,
              'message',
              'Người dùng đã từ chối quyền truy cập tệp.',
            ),
          ),
        );
        messenger.setMockMethodCallHandler(channel, null);
      },
    );
  });
}
