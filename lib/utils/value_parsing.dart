/// Lenient readers for values that come back from Supabase rows.
///
/// Postgres `numeric` columns may arrive as `num` or as `String`, and any
/// column may be `null`. These helpers never throw.
library;

/// Reads [v] as a double; returns [fallback] when it is null or not numeric.
double asDouble(dynamic v, [double fallback = 0.0]) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? fallback;

/// Reads [v] as a double; returns null when it is null or not numeric.
double? asDoubleOrNull(dynamic v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');

/// Reads [v] as an int; returns [fallback] when it is null or not numeric.
int asInt(dynamic v, [int fallback = 0]) =>
    v is num ? v.toInt() : int.tryParse('${v ?? ''}') ?? fallback;

/// `v.toString()`, or an empty string for null.
String asString(dynamic v) => v?.toString() ?? '';

/// Parses an ISO timestamp into local time; null when missing or invalid.
DateTime? asLocalDateTime(dynamic v) =>
    v == null ? null : DateTime.tryParse(v.toString())?.toLocal();

/// Rounds to 2 decimals (paisa), matching the SQL `round(x, 2)` rules.
double round2(double v) => (v * 100).roundToDouble() / 100.0;
