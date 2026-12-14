import 'package:assetone/features/portfolio/presentation/catalog_selector.dart';
import 'package:assetone/features/portfolio/presentation/asset_catalog.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalogs and account categories have choices', () {
    expect(
      assetCatalog[AssetKind.crypto]!.any((e) => e.symbol == 'BTC'),
      isTrue,
    );
    expect(accountInstitutions('Ngân hàng'), contains('Vietcombank'));
    expect(
      catalogFieldOptions(AssetKind.insurance, 'institution'),
      contains('Bảo Việt'),
    );
  });
  testWidgets('search and select without typing a value', (tester) async {
    var selected = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => CatalogSelector(
              label: 'Ngân hàng',
              options: bankOptions,
              value: selected,
              required: true,
              onChanged: (v) => setState(() => selected = v),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Chọn Ngân hàng'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Vietcombank');
    await tester.pumpAndSettle();
    final bankResult = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.widgetWithText(ListTile, 'Vietcombank'),
    );
    expect(bankResult, findsOneWidget);
    await tester.tap(bankResult);
    await tester.pumpAndSettle();
    expect(selected, 'Vietcombank');
  });
}
