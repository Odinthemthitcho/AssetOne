import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:assetone/app/shell/portfolio_shell.dart';
import 'package:assetone/core/storage/local_storage.dart';
import 'package:assetone/features/auth/data/local_auth.dart';
import 'package:assetone/core/theme/app_theme.dart';
import 'package:assetone/features/portfolio/data/portfolio_store.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    testWidgets('Dashboard budget, expense and transaction search at $width', (
      t,
    ) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 720);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final s = PortfolioStore(MemoryStorage());
      await s.open('mobile', seedDemo: true);
      addTearDown(s.dispose);
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: PortfolioShell(
            store: s,
            profile: LocalProfile.guest,
            demo: true,
            onSignOut: () {},
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await t.tap(find.text('Ngân sách'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Đặt ngân sách'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), '9000000');
      await t.tap(find.text('Lưu'));
      await t.pumpAndSettle();
      expect(s.planFor(DateTime.now()).limit, 9000000);
      await t.pageBack();
      await t.pumpAndSettle();
      final old = s.planFor(DateTime.now()).spent;
      await t.tap(find.text('Ghi chi'));
      await t.pumpAndSettle();
      await t.enterText(find.widgetWithText(TextFormField, 'Số tiền'), '45000');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      await t.tap(find.text('Lưu'));
      await t.pumpAndSettle();
      expect(s.planFor(DateTime.now()).spent, old + 45000);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await t.tap(find.text('Giao dịch'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField), 'ăn uống');
      await t.pumpAndSettle();
      expect(find.textContaining('45.000 ₫'), findsWidgets);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
