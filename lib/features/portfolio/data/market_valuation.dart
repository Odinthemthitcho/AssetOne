import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/market_quote.dart';
import '../domain/portfolio_models.dart';
import 'portfolio_store.dart';

Future<MarketQuote> fetchMarketQuote(
  ApiClient api,
  AssetKind kind,
  String symbol,
) async {
  final result = await api.get(
    '/api/market/quote',
    query: {'kind': kind.name, 'symbol': symbol.trim().toUpperCase()},
  );
  final data = result['data'];
  if (data is! Map) throw const FormatException('Không có báo giá.');
  return MarketQuote.fromJson(data, kind, symbol);
}

/// Sequential provider requests; shared quotes for duplicate symbols per run.
Future<({int updated, int failed})> refreshPortfolioMarket(
  PortfolioStore store,
  ApiClient api, {
  required bool Function() active,
}) async {
  final positions = store.positions
      .where(
        (p) =>
            !p.closed &&
            p.details['valuationMode'] != 'manual' &&
            supportsMarketQuote(p.kind, marketSymbolForPosition(p)),
      )
      .toList();
  final quotes = <String, MarketQuote?>{};
  var updated = 0, failed = 0;
  for (final p in positions) {
    if (!active()) break;
    try {
      final key = '${p.kind.name}:${marketSymbolForPosition(p)}';
      if (!quotes.containsKey(key)) {
        try {
          quotes[key] = await fetchMarketQuote(
            api,
            p.kind,
            marketSymbolForPosition(p),
          );
        } on ApiException catch (error) {
          if (error.statusCode == 401) rethrow;
          quotes[key] = null;
        } catch (_) {
          quotes[key] = null;
        }
      }
      if (!active()) break;
      final quote = quotes[key];
      if (quote == null) {
        failed++;
        continue;
      }
      await store.applyMarketQuote(expected: p, quote: quote);
      updated++;
    } on ApiException catch (error) {
      if (error.statusCode == 401) rethrow;
      failed++;
    } catch (_) {
      failed++;
    }
  }
  return (updated: updated, failed: failed);
}
