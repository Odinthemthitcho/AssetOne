import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Displays a publicly embeddable chart without writing prices to the ledger.
final class MarketPricePreview extends StatelessWidget {
  /// Uses the HODL chart for a Vietnamese stock symbol.
  const MarketPricePreview.stock({required this.symbol, super.key})
    : _isEtf = false;

  /// Shows the FireAnt quote and chart link for an ETF listed on HOSE.
  const MarketPricePreview.etf({required this.symbol, super.key})
    : _isEtf = true;

  /// The ticker shown by the chart provider.
  final String symbol;
  final bool _isEtf;

  Uri _embedAddress(BuildContext context) {
    final theme = Theme.of(context).brightness.name;
    if (_isEtf) {
      return Uri.https('www.fireant.vn', '/Widgets/Quote', {
        'container_id': 'fan-quote-assetone',
        'symbols': symbol,
        'locale': 'vi',
        'price_line_color': '#71BDDF',
        'grid_color': '#999999',
        'label_color': '#999999',
        'height': '300px',
      });
    }
    return Uri(
      scheme: 'https',
      host: 'hodl.vn',
      pathSegments: ['embed', 'mini-chart', symbol],
      queryParameters: {'theme': theme, 'lang': 'vi'},
    );
  }

  @override
  Widget build(BuildContext context) {
    final chart = _embedAddress(context);
    final provider = _isEtf ? 'FireAnt' : 'HODL.VN';
    final source = Uri(
      scheme: 'https',
      host: 'hodl.vn',
      pathSegments: ['symbol', symbol.toLowerCase()],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_isEtf)
          Text(
            'Giá giao dịch · nghìn đồng/CCQ',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        if (WebViewPlatform.instance != null)
          _QuoteChart(
            key: ValueKey(chart),
            address: chart,
            provider: provider,
            height: _isEtf ? 320 : 340,
          ),
        if (_isEtf)
          TextButton(
            onPressed: () {
              final priceChart = Uri.https('fireant.vn', '/embed', {
                'widget': 'mini-chart',
                'symbol': symbol,
              });
              unawaited(_openSource(context, priceChart, provider));
            },
            child: const Text('Xem giá và biểu đồ trên FireAnt'),
          )
        else
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              TextButton(
                onPressed: () {
                  unawaited(_openSource(context, source, provider));
                },
                child: Text('Giá $symbol'),
              ),
              const Text(' · dữ liệu từ '),
              TextButton(
                onPressed: () {
                  unawaited(
                    _openSource(context, Uri.https('hodl.vn', '/'), provider),
                  );
                },
                child: const Text('HODL.VN'),
              ),
            ],
          ),
      ],
    );
  }

  Future<void> _openSource(
    BuildContext context,
    Uri address,
    String provider,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    var opened = false;
    try {
      opened = await launchUrl(address, mode: LaunchMode.externalApplication);
    } on PlatformException {
      opened = false;
    }
    if (!opened && context.mounted) {
      messenger.showSnackBar(
        SnackBar(content: Text('Chưa mở được trang $provider.')),
      );
    }
  }
}

enum _ChartStatus { loading, available, unavailable }

final class _QuoteChart extends StatefulWidget {
  const _QuoteChart({
    required this.address,
    required this.provider,
    required this.height,
    super.key,
  });

  final Uri address;
  final String provider;
  final double height;

  @override
  State<_QuoteChart> createState() => _QuoteChartState();
}

final class _QuoteChartState extends State<_QuoteChart> {
  final _controller = WebViewController();
  _ChartStatus _status = _ChartStatus.loading;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    _loadChart();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  void _loadChart() {
    _timeout?.cancel();
    _timeout = Timer(
      const Duration(seconds: 15),
      () => _finish(_ChartStatus.unavailable),
    );
    unawaited(_configureChart());
  }

  Future<void> _configureChart() async {
    try {
      await _controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      if (!mounted) return;
      await _controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) => _isChart(request.url)
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (url) {
            if (_status == _ChartStatus.loading && _isChart(url)) {
              _finish(_ChartStatus.available);
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true) {
              _finish(_ChartStatus.unavailable);
            }
          },
          onHttpError: (error) {
            if (_isChart(error.request?.uri.toString())) {
              _finish(_ChartStatus.unavailable);
            }
          },
        ),
      );
      if (!mounted) return;
      await _controller.loadRequest(widget.address);
    } on PlatformException {
      _finish(_ChartStatus.unavailable);
    }
  }

  bool _isChart(String? address) {
    final uri = Uri.tryParse(address ?? '');
    final expected = widget.address;
    return uri != null &&
        uri.scheme == 'https' &&
        (uri.host == expected.host ||
            (expected.host == 'hodl.vn' && uri.host == 'www.hodl.vn')) &&
        uri.userInfo.isEmpty &&
        uri.port == 443 &&
        uri.path == expected.path &&
        uri.queryParameters['symbols'] == expected.queryParameters['symbols'];
  }

  void _finish(_ChartStatus status) {
    _timeout?.cancel();
    if (!mounted || status == _status) return;
    setState(() => _status = status);
  }

  void _retry() {
    setState(() => _status = _ChartStatus.loading);
    _loadChart();
  }

  @override
  Widget build(BuildContext context) {
    final notice = switch (_status) {
      _ChartStatus.loading => const Text('Đang tải giá và biểu đồ…'),
      _ChartStatus.available => null,
      _ChartStatus.unavailable => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Chưa tải được biểu đồ ${widget.provider}.'),
          TextButton(onPressed: _retry, child: const Text('Thử lại')),
        ],
      ),
    };
    return SizedBox(
      height: widget.height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeSemantics(
            excluding: notice != null,
            child: WebViewWidget(controller: _controller),
          ),
          if (notice != null)
            ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainer,
              child: Center(child: Semantics(liveRegion: true, child: notice)),
            ),
        ],
      ),
    );
  }
}
