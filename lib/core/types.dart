/*
Commentary for this file

Row is a database row. AppException carries a user-facing Indonesian message and is the only exception type the
UI shows verbatim. The as* helpers convert loosely typed SQLite values safely.
*/

typedef Row = Map<String, Object?>;

class AppException implements Exception {
  AppException(this.message);
  final String message;

  @override
  String toString() => message;
}

int asInt(Object? v) => v == null ? 0 : (v as num).toInt();
double asDouble(Object? v) => v == null ? 0 : (v as num).toDouble();
String asStr(Object? v) => v?.toString() ?? '';
