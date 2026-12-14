import 'package:flutter/material.dart';

import '../domain/market_quote.dart';
import '../domain/portfolio_models.dart';

/// Display only: the form owns fetching, mode changes, and persistence.
class MarketValuationCard extends StatelessWidget {
  const MarketValuationCard({
    super.key,
    required this.quote,
    required this.quantity,
    required this.unit,
    required this.applied,
    required this.busy,
    required this.signedIn,
    this.kind,
    this.emptyMessage,
    this.error,
    this.pricePreview,
    this.onRefresh,
    this.onToggleMode,
  });

  final MarketQuote? quote;
  final String? quantity;
  final String unit;
  final bool applied;
  final bool busy;
  final bool signedIn;
  final AssetKind? kind;
  final String? emptyMessage;
  final String? error;
  final Widget? pricePreview;
  final VoidCallback? onRefresh;
  final VoidCallback? onToggleMode;

  String _formatDecimal(String value) {
    final parts = value.split('.');
    final whole = int.tryParse(parts.first);
    if (whole == null) return value;
    return PortfolioAmounts.formatInteger(whole) +
        (parts.length > 1 ? ',${parts.last}' : '');
  }

  String _formatTime(MarketQuote quote) {
    final showDayOnly =
        quote.observedDateOnly ||
        quote.kind == AssetKind.bond ||
        quote.kind == AssetKind.fund;
    final d = showDayOnly
        ? marketDisplayDate(quote.kind, quote.observedAt)
        : quote.observedAt.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    final day = '${two(d.day)}/${two(d.month)}/${d.year}';
    return showDayOnly
        ? day
        : '$day · ${two(d.hour)}:${two(d.minute)}:${two(d.second)}';
  }

  Widget _panel(
    BuildContext context,
    List<Widget> children, {
    bool highlight = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: highlight
          ? colors.primary.withValues(alpha: .08)
          : colors.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: highlight
              ? colors.primary.withValues(alpha: .45)
              : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final caption = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final amount = theme.textTheme.headlineSmall?.copyWith(
      color: colors.primary,
      fontWeight: FontWeight.w700,
    );
    final q = quote;
    final isFund = (kind ?? q?.kind) == AssetKind.fund;
    final updateLabel = switch ((isFund, q == null)) {
      (true, true) => 'Lấy NAV công bố',
      (true, false) => 'Cập nhật NAV',
      (false, true) => 'Lấy giá thị trường tham khảo',
      (false, false) => 'Cập nhật báo giá',
    };
    final loadingLabel = isFund ? 'Đang tải NAV…' : 'Đang tải báo giá…';
    final canonical = PortfolioAmounts.parseDecimal(quantity ?? '');
    final qty =
        canonical != null && PortfolioDecimal.parse(canonical).isPositive
        ? canonical
        : null;
    final stale =
        q != null && !isQuoteFresh(q.kind, q.observedAt, DateTime.now());
    String? total;
    if (q != null && applied && qty != null) {
      try {
        total = PortfolioAmounts.formatVnd(q.valueFor(qty));
      } on FormatException {
        total = null;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panel(context, [
          Row(
            children: [
              Icon(Icons.show_chart, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isFund ? 'NAV mỗi chứng chỉ quỹ' : 'Đơn giá thị trường',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (q == null)
            pricePreview ??
                Text(
                  busy
                      ? loadingLabel
                      : emptyMessage ??
                            (isFund ? 'Chưa có NAV' : 'Chưa có báo giá'),
                  style: theme.textTheme.titleMedium,
                )
          else ...[
            Text('${_formatDecimal(q.unitPrice)} ₫', style: amount),
            Text('Mỗi $unit · VND', style: caption),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            Text('Nguồn báo giá', style: caption),
            Text(q.source, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Text(switch (q.kind) {
              AssetKind.bond => 'Ngày giao dịch (Việt Nam)',
              AssetKind.fund => 'Ngày định giá (Việt Nam)',
              _ when q.observedDateOnly => 'Ngày báo giá',
              _ => 'Thời điểm báo giá (giờ thiết bị)',
            }, style: caption),
            Text(_formatTime(q), style: theme.textTheme.bodyMedium),
            const SizedBox(height: 8),
            Text(
              stale
                  ? 'Báo giá đã quá hạn'
                  : error != null
                  ? 'Đang giữ báo giá lần trước'
                  : 'Báo giá tham khảo',
              style: caption,
            ),
          ],
          if (!signedIn) ...[
            const SizedBox(height: 8),
            Text('Cần đăng nhập để lấy báo giá.', style: caption),
          ],
          if (error case final message?) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
              ),
            ),
          ],
          if (pricePreview != null) ...[
            const SizedBox(height: 8),
            Text(
              'Tự điền giá trị danh mục cần kết nối API báo giá.',
              style: caption,
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: busy ? null : onRefresh,
            icon: busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            label: Text(
              busy
                  ? loadingLabel
                  : pricePreview != null
                  ? 'Kiểm tra nguồn giá danh mục'
                  : updateLabel,
            ),
          ),
        ]),
        if (q != null) ...[
          const SizedBox(height: 12),
          _panel(context, [
            Text(
              applied ? 'Định giá theo thị trường' : 'Định giá thủ công',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            if (applied) ...[
              Text('Số lượng đang nắm giữ', style: caption),
              Text(
                qty != null
                    ? '${_formatDecimal(qty)} $unit'
                    : 'Chưa có số lượng hợp lệ',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 12),
              Text('Tổng giá trị hiện tại', style: caption),
              Text(total ?? 'Chưa tính được', style: amount),
              const SizedBox(height: 6),
              Text(
                total != null
                    ? 'Số lượng × đơn giá thị trường'
                    : 'Nhập hoặc kiểm tra số lượng để tính tổng giá trị.',
                style: caption,
              ),
            ] else
              Text(
                'Nhập tổng giá trị vào ô bên dưới. Báo giá phía trên chỉ dùng để tham khảo.',
                style: caption,
              ),
          ], highlight: applied),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: onToggleMode,
            icon: Icon(
              applied ? Icons.edit_outlined : Icons.check_circle_outline,
            ),
            label: Text(
              applied ? 'Dùng định giá thủ công' : 'Áp dụng giá thị trường',
            ),
          ),
        ],
        const SizedBox(height: 4),
        Text(
          'Báo giá không thay đổi giá vốn và không xác minh quyền sở hữu.',
          style: caption,
        ),
      ],
    );
  }
}
