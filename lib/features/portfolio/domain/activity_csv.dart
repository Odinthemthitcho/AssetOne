import 'portfolio_models.dart';

String activityCsv(List<LedgerEntry> items, Map<String, String> accounts) {
  String quote(String raw) {
    final cell = raw.replaceAll(RegExp(r'[\r\n\t]'), ' ');
    final safe = RegExp(r'^[\s\uFEFF]*[=+@-]').hasMatch(cell) ? "'$cell" : cell;
    return '"${safe.replaceAll('"', '""')}"';
  }

  final out = StringBuffer(
    '\uFEFFNgày,Loại,Nhóm,Diễn giải,Tài khoản,Tài khoản nhận,Giá trị VND,Biến động tiền VND,Phí VND,Gốc VND,Lãi VND,Lãi lỗ đã thực hiện VND,Ghi chú\r\n',
  );
  for (final e in items) {
    final cells = [
      e.date.toIso8601String().split('T').first,
      e.type.label,
      e.category,
      e.title,
      accounts[e.accountId] ?? '',
      accounts[e.targetAccountId] ?? '',
    ];
    out.write(
      [
        ...(cells.map(quote)),
        e.amount,
        e.cashDelta,
        e.fee,
        e.principal,
        e.interest,
        e.realizedProfit ?? '',
        quote(e.note),
      ].join(','),
    );
    out.write('\r\n');
  }
  return out.toString();
}
