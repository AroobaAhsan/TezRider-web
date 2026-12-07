library;

double asDouble(dynamic v, [double fallback = 0.0]) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? fallback;

double? asDoubleOrNull(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

int asInt(dynamic v, [int fallback = 0]) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? fallback;

String asString(dynamic v) => v?.toString() ?? '';

DateTime? asLocalDateTime(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

double round2(double v) => (v * 100).roundToDouble() / 100.0;
