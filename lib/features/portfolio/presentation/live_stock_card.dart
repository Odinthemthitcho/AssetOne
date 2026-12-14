import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/live_stock_tick.dart';
import '../domain/portfolio_amounts.dart';

/// Displays displayed matched trades without changing the saved portfolio.
class LiveStockCard extends StatefulWidget {
  const LiveStockCard({required this.api, required this.symbol, super.key});

  final EventStreamApiClient api;
  final String symbol;

  @override
  State<LiveStockCard> createState() => _LiveStockCardState();
}

class _LiveStockCardState extends State<LiveStockCard> {
  late final AppLifecycleListener _lifecycle;
  StreamSubscription<Map<String, Object?>>? _stream;
  Timer? _reconnect;
  bool _watching = false;
  int _connection = 0;
  int _failures = 0;
  List<LiveStockTick> _ticks = const [];
  String _status = 'Chưa mở luồng trực tiếp';

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onPause: _stop);
  }

  void _start() {
    setState(() {
      _watching = true;
      _failures = 0;
      _status = 'Đang kết nối SSI…';
    });
    _connect();
  }

  void _connect() {
    final id = ++_connection;
    _stream = widget.api
        .getEvents('/api/market/live', query: {'symbol': widget.symbol})
        .listen(
          (data) {
            if (!mounted || id != _connection) return;
            _failures = 0;
            setState(() => _receive(data));
          },
          onError: (Object error) {
            if (!mounted || id != _connection) return;
            if (error is ApiException && error.statusCode != null) {
              _stop();
              setState(() => _status = error.message);
            } else {
              _retry(id);
            }
          },
          onDone: () => _retry(id),
          cancelOnError: true,
        );
  }

  void _receive(Map<String, Object?> data) {
    final state = data['state'];
    final tick = LiveStockTick.read(data['tick'], widget.symbol);
    _status = switch (state) {
      'connected' => 'Đã kết nối SSI · giờ hiện ở giao dịch gần nhất',
      'reconnecting' => 'SSI gián đoạn · đang kết nối lại',
      _ => 'Đang chờ dữ liệu khớp lệnh',
    };
    if (tick == null) return;
    final previous = _ticks.lastOrNull;
    if (previous != null && tick.observedAt.isBefore(previous.observedAt)) {
      return;
    }
    _ticks = List.unmodifiable([
      ..._ticks
          .skip(_ticks.length >= 180 ? 1 : 0)
          .where((item) => item.observedAt != tick.observedAt),
      tick,
    ]);
  }

  void _retry(int id) {
    if (!mounted ||
        !_watching ||
        id != _connection ||
        _reconnect?.isActive == true) {
      return;
    }
    if (++_failures > 3) {
      _stop();
      setState(() => _status = 'Mất kết nối. Chọn xem giá để thử lại.');
      return;
    }
    setState(() => _status = 'Đang kết nối lại…');
    _reconnect = Timer(Duration(seconds: 2 * _failures), _connect);
  }

  void _stop() {
    _connection++;
    _reconnect?.cancel();
    final stream = _stream;
    _stream = null;
    if (stream != null) {
      unawaited(
        stream.cancel().catchError(
          (Object _) => debugPrint('SSI stream close failed'),
        ),
      );
    }
    if (mounted && _watching) {
      setState(() {
        _watching = false;
        _status = 'Đã dừng nhận giá';
      });
    }
  }

  @override
  void dispose() {
    _watching = false;
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tick = _ticks.lastOrNull;
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Giá khớp lệnh · ${widget.symbol}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (tick != null) ...[
              Text(
                PortfolioAmounts.formatVnd(tick.price),
                style: theme.textTheme.headlineSmall,
              ),
              Text('Giao dịch gần nhất · ${_time(tick.observedAt)}'),
            ],
            Text(_status),
            if (_ticks.length > 1)
              Semantics(
                image: true,
                label:
                    'Biểu đồ giá từ ${PortfolioAmounts.formatVnd(_ticks.first.price)} đến '
                    '${PortfolioAmounts.formatVnd(_ticks.last.price)}',
                child: SizedBox(
                  width: double.infinity,
                  height: 104,
                  child: CustomPaint(
                    painter: _StockLine(_ticks, theme.colorScheme.primary),
                  ),
                ),
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _watching ? _stop : _start,
              icon: Icon(_watching ? Icons.pause_outlined : Icons.show_chart),
              label: Text(_watching ? 'Dừng nhận giá' : 'Xem giá trực tiếp'),
            ),
          ],
        ),
      ),
    );
  }

  String _time(DateTime time) =>
      '${time.toUtc().add(const Duration(hours: 7)).toIso8601String().substring(0, 19).replaceFirst('T', ' ')} (UTC+7)';
}

class _StockLine extends CustomPainter {
  const _StockLine(this.points, this.color);
  final List<LiveStockTick> points;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final first = points.first.observedAt;
    final seconds = points.last.observedAt.difference(first).inSeconds;
    var min = points.first.price;
    var max = min;
    for (final point in points) {
      if (point.price < min) min = point.price;
      if (point.price > max) max = point.price;
    }
    final path = Path();
    for (final (index, point) in points.indexed) {
      final x = seconds == 0
          ? 0.0
          : size.width * point.observedAt.difference(first).inSeconds / seconds;
      final y = max == min
          ? size.height / 2
          : 6 + (size.height - 12) * (max - point.price) / (max - min);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = 2
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _StockLine oldDelegate) =>
      oldDelegate.points != points || oldDelegate.color != color;
}
