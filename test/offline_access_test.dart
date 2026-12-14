import 'package:assetone/app/app.dart';
import 'package:assetone/app/di/app_dependencies.dart';
import 'package:assetone/core/config/app_config.dart';
import 'package:assetone/core/storage/local_storage.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'First run, local book and demo are separate even after reopening',
    (tester) async {
      FlutterSecureStorage.setMockInitialValues({});
      final deps = AppDependencies(
        const AppConfig(environment: 'test', useDemoData: true),
        storage: MemoryStorage(),
      );
      addTearDown(deps.dispose);
      await tester.pumpWidget(AssetOneApp(dependencies: deps));
      await tester.pumpAndSettle();
      Future<void> tap(String label) async {
        if (find.text(label).evaluate().isEmpty) {
          await tester.drag(
            find.byKey(const PageStorageKey('assetone-profile')),
            const Offset(0, -450),
          );
          await tester.pumpAndSettle();
        }
        expect(find.text(label), findsWidgets);
        await tester.ensureVisible(find.text(label).first);
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).first);
        await tester.pumpAndSettle();
      }

      await tap('Bỏ qua');
      await tap('Dùng ngay trên máy');
      expect(deps.portfolio.accounts, isEmpty);
      await deps.portfolio.createAccount(
        name: 'Riêng',
        openingBalance: 1930000,
      );
      await tester.pumpAndSettle();
      await tap('Cá nhân');
      await tap('Đóng sổ cá nhân');
      await tap('Xem dữ liệu mẫu');
      expect(deps.portfolio.isDemo, true);
      expect(deps.portfolio.accounts.any((a) => a.name == 'Riêng'), false);
      await tap('Cá nhân');
      await tap('Thoát chế độ khách');
      await tap('Dùng ngay trên máy');
      expect(deps.portfolio.totals.netWorth, 1930000);
      await tester.tap(find.byTooltip('Ẩn số dư'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1.930.000'), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
