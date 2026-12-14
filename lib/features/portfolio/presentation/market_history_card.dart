import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_exception.dart';
import '../domain/market_history.dart';
import '../domain/market_quote.dart';
import '../domain/portfolio_models.dart';

String _price(double value, {AssetKind? kind}) {
  if (kind == AssetKind.fund &&
      value.isFinite &&
      value <= PortfolioAmounts.maxVnd) {
    final parts = value.toStringAsFixed(2).split('.');
    return '${PortfolioAmounts.formatInteger(int.parse(parts.first))},${parts.last} ₫';
  }
  return value >= 1
      ? PortfolioAmounts.formatVnd(value.round())
      : '${value.toStringAsPrecision(6).replaceAll('.', ',')} ₫';
}

String _day(DateTime date, {AssetKind? marketKind}) {
  final d = marketDisplayDate(marketKind, date);
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

String _axis(double v) => v >= 1000000000
    ? '${(v / 1000000000).toStringAsFixed(1)} tỷ'
    : v >= 1000000
    ? '${(v / 1000000).toStringAsFixed(1)} tr'
    : v >= 1000
    ? '${(v / 1000).toStringAsFixed(1)}k'
    : v.toStringAsPrecision(3);

/// All asset forms display this section. Unsupported sources remain empty, not simulated.
class MarketHistoryCard extends StatefulWidget {
  const MarketHistoryCard({
    super.key,
    required this.kind,
    required this.symbol,
    required this.unit,
    required this.supported,
    required this.local,
    required this.purchases,
    this.quote,
    this.api,
    this.draft,
    this.averageCost,
    this.manualValue,
    this.demo = false,
    this.averageLabel = 'Giá vốn lệnh đang nhập',
    this.recorded = const [],
    this.hidePurchases = false,
  });
  final AssetKind kind;
  final String symbol;
  final String unit;
  final bool supported;
  final List<MarketObservation> local;
  final List<PurchasePoint> purchases;
  final MarketQuote? quote;
  final ApiClient? api;
  final PurchasePoint? draft;
  final double? averageCost;
  final int? manualValue;
  final bool demo;
  final String averageLabel;
  final List<MarketObservation> recorded;
  final bool hidePurchases;
  @override
  State<MarketHistoryCard> createState() => _MarketHistoryCardState();
}

class _MarketHistoryCardState extends State<MarketHistoryCard> {
  int _days = 30, _request = 0;
  bool _loading = false;
  String? _error;
  List<MarketObservation> _remote = [];
  int? _coveredDays;
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant MarketHistoryCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.kind != widget.kind ||
        oldWidget.symbol != widget.symbol ||
        oldWidget.api != widget.api ||
        oldWidget.supported != widget.supported ||
        ((widget.kind == AssetKind.bond || widget.kind == AssetKind.fund) &&
            _error != null &&
            widget.quote != null &&
            oldWidget.quote != widget.quote)) {
      _load();
    }
  }

  Future<void> _load() async {
    final request = ++_request;
    setState(() {
      _remote = [];
      _error = null;
      _coveredDays = null;
      _loading = widget.supported && widget.api != null;
    });
    if (!_loading) return;
    final kind = widget.kind, symbol = widget.symbol, days = _days;
    try {
      final r = await widget.api!.get(
        '/api/market/history',
        query: {'kind': kind.name, 'symbol': symbol, 'days': '$days'},
      );
      final data = r['data'];
      if (data is! Map ||
          data['kind'] != kind.name ||
          data['symbol'] != symbol ||
          data['currency'] != 'VND' ||
          data['requestedDays'] != days ||
          data['source'] is! String ||
          data['points'] is! List) {
        throw const FormatException('Phản hồi lịch sử giá không đúng tài sản.');
      }
      final rawPoints = data['points'] as List;
      final points = <MarketObservation>[];
      for (final row in rawPoints) {
        if (row is! Map) continue;
        final point = MarketObservation.read(row, data['source'] as String);
        if (point != null) points.add(point);
      }
      if (points.isEmpty &&
          (rawPoints.isNotEmpty ||
              (kind != AssetKind.bond && kind != AssetKind.fund))) {
        throw const FormatException('Chưa có điểm giá hợp lệ.');
      }
      if (!mounted || request != _request) return;
      setState(() {
        _remote = points;
        _coveredDays = data['coveredDays'] is int
            ? data['coveredDays'] as int
            : null;
      });
    } catch (error) {
      if (mounted && request == _request) {
        setState(
          () => _error = switch (error) {
            ApiException(code: 'market_source_not_configured') =>
              widget.kind == AssetKind.fund
                  ? 'Biểu đồ sẽ hiện các kỳ NAV đã ghi nhận khi có dữ liệu.'
                  : 'Nguồn lịch sử giá chưa được kết nối. Biểu đồ dùng báo giá đã ghi nhận (nếu có).',
            _ => 'Chưa tải được lịch sử giá bên ngoài. Hãy thử cập nhật lại.',
          },
        );
      }
    } finally {
      if (mounted && request == _request) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _request++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), colors = theme.colorScheme;
    final now = DateTime.now();
    final q = widget.quote;
    final observations = widget.supported
        ? observationsInRange(
            [
              ..._remote,
              ...widget.local,
              if (q != null &&
                  q.symbol == widget.symbol &&
                  q.kind == widget.kind)
                MarketObservation.quote(q),
            ],
            _days,
            now,
          )
        : <MarketObservation>[];
    final buys = <PurchasePoint>[
      if (!widget.hidePurchases) ...widget.purchases,
      if (!widget.hidePurchases && widget.draft != null) widget.draft!,
    ]..sort((a, b) => a.date.compareTo(b.date));
    final visibleBuys = buys
        .where(
          (p) =>
              !p.date.isBefore(now.subtract(Duration(days: _days))) &&
              !p.date.isAfter(now),
        )
        .toList();
    final sources = observations.map((p) => p.source).toSet().join(' · ');
    final latest = observations.lastOrNull;
    final change = observations.length > 1
        ? (observations.last.price / observations.first.price - 1) * 100
        : null;
    final caption = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Material(
      color: colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.insights_outlined, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.kind == AssetKind.fund
                        ? 'Biểu đồ NAV/CCQ'
                        : 'Biểu đồ giá thị trường',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                if (widget.supported && widget.api != null)
                  IconButton(
                    tooltip: 'Tải lại lịch sử giá',
                    onPressed: _loading ? null : _load,
                    icon: const Icon(Icons.refresh),
                  ),
              ],
            ),
            if (widget.demo)
              Text(
                'Hồ sơ demo: giao dịch có thể là dữ liệu mẫu.',
                style: caption,
              ),
            if (widget.symbol.isNotEmpty)
              Text(
                '${widget.symbol} · ${widget.unit.isEmpty ? 'VND' : widget.unit}',
                style: caption,
              ),
            if (latest != null) ...[
              const SizedBox(height: 8),
              Text(
                _price(latest.price, kind: widget.kind),
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Điểm giá gần nhất · ${_day(latest.date, marketKind: widget.kind)}',
                style: caption,
              ),
              if (change != null)
                Text(
                  'Biến động giá ${change >= 0 ? '+' : ''}${change.toStringAsFixed(2)}% trong kỳ',
                  style: TextStyle(
                    color: change >= 0 ? colors.primary : colors.error,
                  ),
                ),
            ],
            const SizedBox(height: 8),
            if (widget.supported)
              Wrap(
                spacing: 6,
                children: [
                  for (final days in [7, 30, 90])
                    ChoiceChip(
                      label: Text('${days}N'),
                      selected: _days == days,
                      onSelected: (_) {
                        if (_days != days) {
                          setState(() => _days = days);
                          _load();
                        }
                      },
                    ),
                ],
              ),
            if (_loading) const LinearProgressIndicator(),
            const SizedBox(height: 10),
            if (observations.isEmpty && visibleBuys.isEmpty)
              Container(
                height: 160,
                alignment: Alignment.center,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.show_chart,
                      size: 36,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      widget.supported
                          ? 'Chưa có lịch sử giá'
                          : 'Chưa có nguồn giá thị trường phù hợp',
                      textAlign: TextAlign.center,
                    ),
                    Text(
                      widget.kind == AssetKind.fund && _coveredDays != null
                          ? 'Chưa có kỳ NAV được công bố trong khoảng đã tra.'
                          : widget.kind == AssetKind.bond &&
                                _coveredDays != null
                          ? 'HNX chưa công bố giao dịch của mã này trong khoảng đã tra.'
                          : widget.supported
                          ? 'Hãy cập nhật báo giá để ghi nhận điểm đầu tiên.'
                          : 'Giá trị hồ sơ được ghi nhận riêng, không tạo đường giá giả.',
                      style: caption,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              _PriceChart(
                key: ValueKey('${widget.kind.name}:${widget.symbol}:$_days'),
                observations: observations,
                purchases: visibleBuys,
                average: widget.averageCost,
                start: now.subtract(Duration(days: _days)),
                end: now,
                averageLabel: widget.averageLabel,
                marketKind: widget.kind,
              ),
            if (!widget.supported &&
                widget.manualValue != null &&
                widget.manualValue! >= 0) ...[
              const SizedBox(height: 6),
              Text(
                'Giá trị hồ sơ đang nhập (không phải giá thị trường)',
                style: caption,
              ),
              Text(
                PortfolioAmounts.formatVnd(widget.manualValue!),
                style: theme.textTheme.titleMedium,
              ),
            ],
            if (observations.length == 1)
              Text(
                'Mới có 1 điểm giá thật; cần ít nhất 2 điểm để vẽ đường.',
                style: caption,
              ),
            if (_coveredDays != null && _coveredDays! < _days)
              Text(
                'Nguồn chỉ cung cấp tối đa $_coveredDays ngày trong khoảng đã chọn.',
                style: caption,
              ),
            if (_error != null) Text(_error!, style: caption),
            if (sources.isNotEmpty) Text('Nguồn: $sources', style: caption),
            if (!widget.supported &&
                widget.recorded.isNotEmpty &&
                !widget.hidePurchases) ...[
              const SizedBox(height: 12),
              const Divider(),
              Text(
                'Lịch sử định giá đã ghi nhận',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                'Giá trị toàn bộ hồ sơ do người dùng ghi nhận, không phải giá thị trường.',
                style: caption,
              ),
              _PriceChart(
                observations: [...widget.recorded]
                  ..sort((a, b) => a.date.compareTo(b.date)),
                purchases: const [],
                average: null,
                start: widget.recorded
                    .map((p) => p.date)
                    .reduce((a, b) => a.isBefore(b) ? a : b)
                    .subtract(const Duration(hours: 12)),
                end: widget.recorded
                    .map((p) => p.date)
                    .reduce((a, b) => a.isAfter(b) ? a : b)
                    .add(const Duration(hours: 12)),
                recordedLine: true,
              ),
            ],
            const SizedBox(height: 12),
            const Divider(),
            Text(
              'Lịch sử mua từng đợt',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Chỉ gồm giao dịch mua có đơn giá VND đã ghi nhận. Giao dịch cũ thiếu đơn giá không được suy đoán. Giao dịch đang nhập được đánh dấu riêng.',
              style: caption,
            ),
            if (widget.hidePurchases)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(
                  'Đang ẩn thông tin sở hữu và giao dịch.',
                  style: caption,
                ),
              )
            else if (buys.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(
                  'Chưa có giao dịch mua đủ dữ liệu.',
                  style: caption,
                ),
              )
            else ...[
              const SizedBox(height: 10),
              _PriceChart(
                observations: const [],
                purchases: buys,
                average: null,
                start: buys.first.date.subtract(const Duration(hours: 12)),
                end: buys.last.date.add(const Duration(hours: 12)),
                purchaseLine: true,
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  horizontalMargin: 4,
                  columnSpacing: 16,
                  columns: const [
                    DataColumn(label: Text('Ngày')),
                    DataColumn(label: Text('SL')),
                    DataColumn(label: Text('Đơn giá')),
                    DataColumn(label: Text('Phí')),
                    DataColumn(label: Text('Tổng tiền')),
                  ],
                  rows: [
                    for (final p in buys.reversed.take(50))
                      DataRow(
                        cells: [
                          DataCell(
                            Text(
                              '${_day(p.date)}${p.draft ? ' · Chưa lưu' : ''}',
                            ),
                          ),
                          DataCell(Text(p.quantity)),
                          DataCell(Text(_price(p.price, kind: widget.kind))),
                          DataCell(Text(PortfolioAmounts.formatVnd(p.fee))),
                          DataCell(Text(PortfolioAmounts.formatVnd(p.total))),
                        ],
                      ),
                  ],
                ),
              ),
              if (buys.length > 50)
                Text('Bảng hiển thị 50 giao dịch gần nhất.', style: caption),
            ],
          ],
        ),
      ),
    );
  }
}

class _PriceChart extends StatefulWidget {
  const _PriceChart({
    super.key,
    required this.observations,
    required this.purchases,
    required this.average,
    required this.start,
    required this.end,
    this.purchaseLine = false,
    this.recordedLine = false,
    this.averageLabel = 'Giá vốn lệnh đang nhập',
    this.marketKind,
  });
  final List<MarketObservation> observations;
  final List<PurchasePoint> purchases;
  final double? average;
  final DateTime start, end;
  final bool purchaseLine, recordedLine;
  final String averageLabel;
  final AssetKind? marketKind;
  @override
  State<_PriceChart> createState() => _PriceChartState();
}

class _PriceChartState extends State<_PriceChart> {
  double? _selected;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final market = widget.observations
        .map(
          (p) => (
            date: p.date,
            price: p.price,
            dateLabel: _day(p.date, marketKind: widget.marketKind),
            label: widget.recordedLine
                ? 'Định giá ghi nhận · ${p.source}'
                : 'Thị trường · ${p.source}',
          ),
        )
        .toList();
    final buys = widget.purchases
        .map(
          (p) => (
            date: p.date,
            price: p.price,
            dateLabel: _day(p.date),
            label: p.draft ? 'Mua đang nhập (chưa lưu)' : 'Giá mua đã ghi nhận',
          ),
        )
        .toList();
    final all = [...market, ...buys];
    if (all.isEmpty) return const SizedBox.shrink();
    final duration = math.max(
      1,
      widget.end.difference(widget.start).inMilliseconds,
    );
    double x(DateTime date) =>
        (date.difference(widget.start).inMilliseconds / duration)
            .clamp(0.0, 1.0)
            .toDouble();
    final selected = _selected == null
        ? null
        : all.reduce(
            (a, b) =>
                (x(a.date) - _selected!).abs() <= (x(b.date) - _selected!).abs()
                ? a
                : b,
          );
    final series = widget.purchaseLine ? buys : market;
    final low = all.map((p) => p.price).reduce(math.min),
        high = all.map((p) => p.price).reduce(math.max);
    final avg = widget.average;
    final min = avg != null && avg > 0 ? math.min(low, avg) : low;
    final max = avg != null && avg > 0 ? math.max(high, avg) : high;
    final padding = max == min
        ? math.max(max * .015, 0.00000001)
        : (max - min) * .12;
    final floor = math.max(0.0, min - padding), ceil = max + padding;
    double y(double price) => 1 - (price - floor) / (ceil - floor);
    final gold = colors.brightness == Brightness.dark
        ? const Color(0xFFF2C775)
        : const Color(0xFF865A00);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            void choose(double dx) => setState(
              () => _selected = ((dx - 52) / math.max(1, width - 64))
                  .clamp(0.0, 1.0)
                  .toDouble(),
            );
            return Semantics(
              label: widget.purchaseLine
                  ? 'Biểu đồ các lần mua'
                  : widget.recordedLine
                  ? 'Biểu đồ định giá ghi nhận'
                  : 'Biểu đồ lịch sử giá thị trường',
              child: GestureDetector(
                onTapDown: (d) => choose(d.localPosition.dx),
                onHorizontalDragUpdate: (d) => choose(d.localPosition.dx),
                child: SizedBox(
                  height: 190,
                  width: width,
                  child: CustomPaint(
                    painter: _ChartPainter(
                      series: series
                          .map((p) => Offset(x(p.date), y(p.price)))
                          .toList(),
                      markers: buys
                          .map((p) => Offset(x(p.date), y(p.price)))
                          .toList(),
                      average: avg != null && avg > 0 ? y(avg) : null,
                      selected: selected == null
                          ? null
                          : Offset(x(selected.date), y(selected.price)),
                      floor: floor,
                      ceil: ceil,
                      start: widget.start,
                      end: widget.end,
                      primary: colors.primary,
                      purchase: gold,
                      muted: colors.onSurfaceVariant,
                      grid: colors.outlineVariant,
                      purchaseLine: widget.purchaseLine,
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            if (!widget.purchaseLine)
              _Legend(
                color: colors.primary,
                text: widget.recordedLine
                    ? 'Định giá ghi nhận'
                    : 'Giá thị trường',
              ),
            if (!widget.recordedLine && buys.isNotEmpty)
              _Legend(color: gold, text: 'Điểm mua'),
            if (avg != null && avg > 0)
              _Legend(color: gold, text: widget.averageLabel),
          ],
        ),
        if (selected != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '${selected.dateLabel} · ${_price(selected.price, kind: widget.marketKind)}\n${selected.label}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.text});
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(Icons.circle, size: 9, color: color),
      const SizedBox(width: 5),
      Text(text, style: Theme.of(context).textTheme.bodySmall),
    ],
  );
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.series,
    required this.markers,
    required this.average,
    required this.selected,
    required this.floor,
    required this.ceil,
    required this.start,
    required this.end,
    required this.primary,
    required this.purchase,
    required this.muted,
    required this.grid,
    required this.purchaseLine,
  });
  final List<Offset> series, markers;
  final double? average;
  final Offset? selected;
  final double floor, ceil;
  final DateTime start, end;
  final Color primary, purchase, muted, grid;
  final bool purchaseLine;
  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTRB(
      52,
      12,
      math.max(53.0, size.width - 12),
      size.height - 28,
    );
    Offset at(Offset p) =>
        Offset(rect.left + p.dx * rect.width, rect.top + p.dy * rect.height);
    void text(String value, Offset pos) {
      final painter = TextPainter(
        text: TextSpan(
          text: value,
          style: TextStyle(fontSize: 10, color: muted),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      painter.paint(canvas, pos);
    }

    final g = Paint()
      ..color = grid.withValues(alpha: .5)
      ..strokeWidth = 1;
    for (var i = 0; i < 4; i++) {
      final f = i / 3;
      final yy = rect.top + rect.height * f;
      canvas.drawLine(Offset(rect.left, yy), Offset(rect.right, yy), g);
      text(_axis(ceil - (ceil - floor) * f), Offset(0, yy - 6));
    }
    text(_day(start).substring(0, 5), Offset(rect.left, rect.bottom + 8));
    text(_day(end).substring(0, 5), Offset(rect.right - 32, rect.bottom + 8));
    canvas.save();
    canvas.clipRect(rect.inflate(4));
    if (average != null) {
      final yy = at(Offset(0, average!)).dy;
      final p = Paint()
        ..color = purchase.withValues(alpha: .8)
        ..strokeWidth = 1.4;
      for (double xx = rect.left; xx < rect.right; xx += 9) {
        canvas.drawLine(
          Offset(xx, yy),
          Offset(math.min(xx + 5, rect.right), yy),
          p,
        );
      }
    }
    final color = purchaseLine ? purchase : primary;
    if (series.length > 1) {
      final path = Path()..moveTo(at(series.first).dx, at(series.first).dy);
      for (final p in series.skip(1)) {
        final pt = at(p);
        path.lineTo(pt.dx, pt.dy);
      }
      if (!purchaseLine) {
        final area = Path.from(path)
          ..lineTo(at(series.last).dx, rect.bottom)
          ..lineTo(at(series.first).dx, rect.bottom)
          ..close();
        canvas.drawPath(
          area,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: .26),
                color.withValues(alpha: .02),
              ],
            ).createShader(rect),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }
    if (series.length == 1) {
      canvas.drawCircle(at(series.first), 4, Paint()..color = color);
    }
    for (final p in markers) {
      canvas.drawCircle(at(p), 4, Paint()..color = purchase);
    }
    if (selected != null) {
      final point = at(selected!);
      canvas.drawLine(
        Offset(point.dx, rect.top),
        Offset(point.dx, rect.bottom),
        Paint()..color = muted.withValues(alpha: .65),
      );
      canvas.drawCircle(point, 5, Paint()..color = primary);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ChartPainter oldDelegate) => true;
}
