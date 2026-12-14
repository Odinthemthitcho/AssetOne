import 'dart:convert';

import 'package:assetone/core/network/http_api_client.dart';
import 'package:assetone/features/portfolio/domain/portfolio_models.dart';
import 'package:assetone/features/portfolio/presentation/asset_appraisal_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  const cases = [
    (saved: '2019', canonical: null, usesCatalog: false),
    (saved: 'g 1.5 cvt', canonical: 'G 1.5 CVT', usesCatalog: true),
    (saved: 'Phiên bản cũ', canonical: null, usesCatalog: true),
  ];
  for (final input in cases) {
    testWidgets('Vucar lookup checks stored variant ${input.saved}', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(420, 920);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final requests = <String>[];
      final api = HttpApiClient(
        baseUrl: 'https://assetone.example.invalid',
        accessTokenProvider: () async => 'fixture-session',
        client: MockClient((request) async {
          requests.add(request.url.path);
          final body = jsonDecode(request.body) as Map<String, Object?>;
          expect(body['year'], 2022);
          if (request.url.path.endsWith('/variants')) {
            expect(body, {'brand': 'Toyota', 'model': 'Vios', 'year': 2022});
            return http.Response(
              jsonEncode({
                'data': {
                  'items': ['G 1.5 CVT', 'E 1.5 MT'],
                },
              }),
              200,
            );
          }
          expect(body['mileage'], 50000);
          if (input.canonical case final name?) {
            expect(body['variant'], name);
          } else {
            expect(body.containsKey('variant'), isFalse);
          }
          return http.Response(
            jsonEncode({
              'data': {
                'kind': 'vehicle',
                'currency': 'VND',
                'basis': 'provider_estimate',
                'source': 'Vucar',
                'sourceUrl': 'https://vucar.vn/ai',
                'fetchedAt': '2026-12-11T05:00:00Z',
                'identity': {...body, 'variant': input.canonical},
                'low': '420000000',
                'high': '480000000',
                'estimate': '450000000',
              },
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);
      await tester.pumpWidget(
        MaterialApp(
          home: AssetAppraisalPage(
            kind: AssetKind.vehicle,
            api: api,
            initial: {
              'brand': 'Toyota',
              'model': 'Vios',
              'year': '2022',
              'mileage': '50000',
              'variant': input.saved,
            },
          ),
        ),
      );
      final lookup = find.text('Lấy giá tham khảo');
      await tester.ensureVisible(lookup);
      await tester.tap(lookup);
      await tester.pumpAndSettle();
      expect(requests, [
        if (input.usesCatalog) '/api/valuation/vehicle/variants',
        '/api/valuation/vehicle',
      ]);
      expect(find.text('420.000.000 ₫ – 480.000.000 ₫'), findsOneWidget);
      expect(
        find.text('Phạm vi · ${input.canonical ?? 'Tất cả phiên bản'}'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
  }
}
