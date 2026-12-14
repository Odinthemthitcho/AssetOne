import 'package:assetone/features/portfolio/domain/market_quote.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:assetone/features/portfolio/presentation/market_valuation_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

MarketQuote fixture() {
  final now = DateTime.now().toUtc().toIso8601String();
  return MarketQuote.fromJson(
    {
      'kind': 'metal',
      'symbol': 'SJC-LUONG',
      'currency': 'VND',
      'unitPrice': 132000000,
      'source': 'Fixture',
      'observedAt': now,
      'fetchedAt': now,
    },
    AssetKind.metal,
    'SJC-LUONG',
  );
}

void main() {
  testWidgets('the stock preview appears without a ledger quote', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: MarketValuationCard(
            quote: null,
            quantity: '10',
            unit: 'Cổ phiếu',
            applied: false,
            busy: false,
            signedIn: true,
            pricePreview: Text('Giá FPT · HODL.VN'),
          ),
        ),
      ),
    );

    expect(find.text('Giá FPT · HODL.VN'), findsOneWidget);
    expect(find.text('Chưa có báo giá'), findsNothing);
    expect(find.text('Áp dụng giá thị trường'), findsNothing);
    expect(find.text('Tổng giá trị hiện tại'), findsNothing);
  });

  testWidgets('separates unit price, holding total and manual mode', (
    tester,
  ) async {
    var refreshed = 0;
    var toggled = 0;
    final quote = fixture();
    Future<void> show(
      String? quantity, {
      bool applied = true,
      String? error,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                child: SingleChildScrollView(
                  child: MarketValuationCard(
                    quote: quote,
                    quantity: quantity,
                    unit: 'Lượng',
                    applied: applied,
                    busy: false,
                    signedIn: true,
                    error: error,
                    onRefresh: () {
                      refreshed++;
                    },
                    onToggleMode: () {
                      toggled++;
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    await show(null);
    expect(find.text('132.000.000 ₫'), findsOneWidget);
    expect(find.text('Chưa tính được'), findsOneWidget);
    await show('2');
    expect(find.text('264.000.000 ₫'), findsOneWidget);
    await tester.ensureVisible(find.text('Cập nhật báo giá'));
    await tester.tap(find.text('Cập nhật báo giá'));
    expect(refreshed, 1);
    await tester.ensureVisible(find.text('Dùng định giá thủ công'));
    await tester.tap(find.text('Dùng định giá thủ công'));
    expect(toggled, 1);
    await show('2', applied: false, error: 'Nguồn báo giá gián đoạn');
    expect(find.text('Đang giữ báo giá lần trước'), findsOneWidget);
    expect(find.text('264.000.000 ₫'), findsNothing);
    expect(find.text('Áp dụng giá thị trường'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
