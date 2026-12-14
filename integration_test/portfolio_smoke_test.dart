import 'package:assetone/app/app.dart';
import 'package:assetone/app/di/app_dependencies.dart';
import 'package:assetone/core/config/app_config.dart';
import 'package:assetone/core/storage/local_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android opens the personal ledger and displays recorded money', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    final dependencies = AppDependencies(
      const AppConfig(environment: 'test', useDemoData: true),
      storage: MemoryStorage(),
    );
    addTearDown(dependencies.dispose);
    await tester.pumpWidget(AssetOneApp(dependencies: dependencies));
    await tester.pumpAndSettle();

    Future<void> choose(String label) async {
      final target = find.text(label).first;
      for (
        var attempt = 0;
        attempt < 30 && target.evaluate().isEmpty;
        attempt++
      ) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(target, findsOneWidget);
      await tester.ensureVisible(target);
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await choose('Bỏ qua');
    await choose('Dùng ngay trên máy');
    expect(dependencies.portfolio.accounts, isEmpty);
    await dependencies.portfolio.createAccount(
      name: 'Ví kiểm thử',
      openingBalance: 175000,
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('175.000'), findsWidgets);
    await choose('Giao dịch');
    expect(find.textContaining('Số dư đầu kỳ'), findsWidgets);
    await choose('Tài sản');
    await tester.tap(find.byTooltip('Ẩn số dư'));
    await tester.pumpAndSettle();
    expect(find.textContaining('175.000'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
