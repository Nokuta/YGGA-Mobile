/*
Commentary for this file

Formatting helpers that replace the PHP functions rupiah(), format_tanggal() and status_badge() labels.
Dates are stored in SQLite as 'yyyy-MM-dd HH:mm:ss' local time (Asia/Jakarta on the target devices), so plain
string comparison orders them correctly. No intl dependency is used, which avoids locale initialisation.
*/

String _p2(int n) => n.toString().padLeft(2, '0');

String toDb(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${_p2(d.month)}-${_p2(d.day)} ${_p2(d.hour)}:${_p2(d.minute)}:${_p2(d.second)}';

DateTime fromDb(String s) => DateTime.parse(s.replaceFirst(' ', 'T'));

String ymd(DateTime d) => '${d.year.toString().padLeft(4, '0')}${_p2(d.month)}${_p2(d.day)}';

const List<String> _monthsShort = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
const List<String> _monthsLong = [
  'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
  'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
];

String fmtDate(Object? v, {bool withTime = true}) {
  if (v == null) return '-';
  final s = v.toString();
  if (s.isEmpty) return '-';
  final d = fromDb(s);
  final base = '${_p2(d.day)} ${_monthsShort[d.month - 1]} ${d.year}';
  return withTime ? '$base ${_p2(d.hour)}:${_p2(d.minute)}' : base;
}

String currentMonthKey() {
  final n = DateTime.now();
  return '${n.year.toString().padLeft(4, '0')}-${_p2(n.month)}';
}

String shiftMonth(String key, int delta) {
  final y = int.parse(key.substring(0, 4));
  final m = int.parse(key.substring(5, 7));
  final d = DateTime(y, m + delta, 1);
  return '${d.year.toString().padLeft(4, '0')}-${_p2(d.month)}';
}

String monthLabel(String key) {
  final y = key.substring(0, 4);
  final m = int.parse(key.substring(5, 7));
  return '${_monthsLong[m - 1]} $y';
}

String rupiah(num amount) {
  final negative = amount < 0;
  final s = amount.abs().round().toString();
  final buf = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    final fromEnd = s.length - i;
    buf.write(s[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) buf.write('.');
  }
  return '${negative ? '-' : ''}Rp $buf';
}

String statusLabel(String s) => s.replaceAll('_', ' ');

double parseNominal(String raw) => double.tryParse(raw.trim().replaceAll('.', '').replaceAll(',', '.')) ?? 0;
