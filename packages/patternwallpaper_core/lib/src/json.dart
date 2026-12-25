/// Small helpers that turn malformed input into [FormatException].
library;

Map<String, Object?> asObject(Object? value, String name) {
  if (value is Map<String, Object?>) return value;
  throw FormatException('"$name" must be an object.');
}

List<Object?> asList(Object? value, String name) {
  if (value is List<Object?>) return value;
  throw FormatException('"$name" must be a list.');
}

double asDouble(Object? value, String name) {
  if (value is num && value.isFinite) return value.toDouble();
  throw FormatException('"$name" must be a finite number.');
}

int asInt(Object? value, String name) {
  if (value is int) return value;
  throw FormatException('"$name" must be an integer.');
}

String asString(Object? value, String name) {
  if (value is String) return value;
  throw FormatException('"$name" must be a string.');
}

T asEnum<T extends Enum>(List<T> values, Object? value, String name) {
  for (final v in values) {
    if (v.name == value) return v;
  }
  throw FormatException('"$name" has an unknown value: $value.');
}
