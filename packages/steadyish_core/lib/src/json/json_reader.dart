/// Thrown when JSON does not match the frozen wire contract.
final class WireFormatException implements Exception {
  /// Creates an exception for the value at [path].
  const WireFormatException(this.path, this.message);

  /// JSONPath-style location of the bad value, such as `$.resets[0].id`.
  final String path;

  /// What was wrong, in plain words.
  final String message;

  @override
  String toString() => 'WireFormatException at $path: $message';
}

/// Reads one JSON object strictly: no type conversion, no silent defaults.
///
/// Keys the reader does not ask about are ignored, so a later release can add
/// a section without breaking an app already installed on a phone.
final class JsonReader {
  /// Wraps [raw], which must be a JSON object.
  JsonReader(Object? raw, this.path) : _map = _asMap(raw, path);

  final Map<String, Object?> _map;

  /// Location of this object, used in error messages.
  final String path;

  static Map<String, Object?> _asMap(Object? raw, String path) {
    if (raw is Map<String, Object?>) return raw;
    throw WireFormatException(path, 'expected an object');
  }

  /// Every key in the object, in file order.
  Iterable<String> get keys => _map.keys;

  /// Whether [key] is missing or null.
  bool isNull(String key) => _map[key] == null;

  /// Reads any string, blank ones included.
  String rawString(String key, {int maxLength = 6000}) {
    final value = _map[key];
    if (value is! String || value.length > maxLength) {
      throw error(key, 'expected a string of at most $maxLength characters');
    }
    return value;
  }

  /// Builds an error for [key] without throwing it.
  WireFormatException error(String key, String message) =>
      WireFormatException('$path.$key', message);

  /// Reads a non-blank string.
  String string(String key, {int maxLength = 6000}) {
    final value = _map[key];
    if (value is! String) throw error(key, 'expected a string');
    if (value.trim().isEmpty) throw error(key, 'must not be empty');
    if (value.length > maxLength) {
      throw error(key, 'longer than $maxLength characters');
    }
    return value;
  }

  /// Reads a non-blank string that may be null or absent.
  String? optionalString(String key, {int maxLength = 6000}) =>
      _map[key] == null ? null : string(key, maxLength: maxLength);

  /// Reads a string that must equal [expected].
  String constant(String key, String expected) {
    final value = string(key);
    if (value != expected) throw error(key, 'expected "$expected"');
    return value;
  }

  /// Reads an integer inside an inclusive range.
  int integer(String key, {required int min, required int max}) {
    final value = _map[key];
    if (value is! int) throw error(key, 'expected an integer');
    if (value < min || value > max) {
      throw error(key, 'must be between $min and $max');
    }
    return value;
  }

  /// Reads a boolean.
  bool boolean(String key) {
    final value = _map[key];
    if (value is! bool) throw error(key, 'expected true or false');
    return value;
  }

  /// Reads a boolean that may be null or absent.
  bool? optionalBoolean(String key) => _map[key] == null ? null : boolean(key);

  /// Reads a lower-case slug such as `cleaning-for-a-reason`.
  String slug(String key) {
    final value = string(key, maxLength: 80);
    if (!RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(value)) {
      throw error(key, 'expected lower-case letters, digits and hyphens');
    }
    return value;
  }

  /// Reads an https link with a real host, no login, and no odd port.
  String httpsUrl(String key) {
    final value = string(key, maxLength: 2048);
    final uri = Uri.tryParse(value);
    final ok =
        uri != null &&
        uri.scheme == 'https' &&
        uri.host.contains('.') &&
        uri.userInfo.isEmpty &&
        (!uri.hasPort || uri.port == 443) &&
        !value.contains(RegExp(r'\s'));
    if (!ok) throw error(key, 'expected a plain https link');
    return value;
  }

  /// Reads an https link that may be null or absent.
  String? optionalHttpsUrl(String key) =>
      _map[key] == null ? null : httpsUrl(key);

  /// Reads a real calendar day written as `YYYY-MM-DD`.
  String date(String key) {
    final value = string(key, maxLength: 10);
    try {
      parseWireDate(value);
      return value;
    } on FormatException {
      throw error(key, 'expected a calendar day as YYYY-MM-DD');
    }
  }

  /// Reads a UTC instant written as `YYYY-MM-DDTHH:MM:SSZ`.
  DateTime instant(String key) {
    final value = string(key, maxLength: 20);
    if (RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}Z$').hasMatch(value)) {
      final parsed = DateTime.tryParse(value);
      if (parsed != null && formatWireInstant(parsed) == value) return parsed;
    }
    throw error(key, 'expected a UTC time as YYYY-MM-DDTHH:MM:SSZ');
  }

  /// Reads a nested object.
  JsonReader object(String key) => JsonReader(_map[key], '$path.$key');

  /// Reads a nested object that may be null or absent.
  JsonReader? optionalObject(String key) =>
      _map[key] == null ? null : object(key);

  /// Reads a list of objects with a size limit.
  List<JsonReader> objects(String key, {int min = 0, int max = 1000}) {
    final raw = _list(key, min: min, max: max);
    return [
      for (var i = 0; i < raw.length; i++) JsonReader(raw[i], '$path.$key[$i]'),
    ];
  }

  /// Reads a list of non-blank strings.
  List<String> strings(String key, {int min = 0, int max = 1000}) {
    final raw = _list(key, min: min, max: max);
    for (final value in raw) {
      if (value is! String || value.trim().isEmpty) {
        throw error(key, 'expected a list of text values');
      }
    }
    return raw.cast<String>().toList(growable: false);
  }

  /// Reads a non-empty list of integers inside an inclusive range.
  List<int> integers(String key, {required int min, required int max}) {
    final raw = _list(key, min: 1, max: 1000);
    for (final value in raw) {
      if (value is! int || value < min || value > max) {
        throw error(key, 'expected whole numbers between $min and $max');
      }
    }
    return raw.cast<int>().toList(growable: false);
  }

  List<Object?> _list(String key, {required int min, required int max}) {
    final value = _map[key];
    if (value is! List<Object?>) throw error(key, 'expected a list');
    if (value.length < min || value.length > max) {
      throw error(key, 'expected between $min and $max entries');
    }
    return value;
  }
}

final _wireDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

const _englishMonths = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

/// Parses a `YYYY-MM-DD` calendar day as UTC midnight.
///
/// Throws a [FormatException] if [value] is not a real calendar day in
/// `YYYY-MM-DD` format.
DateTime parseWireDate(String value) {
  final match = _wireDatePattern.firstMatch(value);
  if (match != null) {
    final parsed = DateTime.utc(
      int.parse(match[1]!),
      int.parse(match[2]!),
      int.parse(match[3]!),
    );
    if (formatWireDate(parsed) == value) return parsed;
  }
  throw FormatException('expected a calendar day as YYYY-MM-DD', value);
}

/// Formats a day as `YYYY-MM-DD`.
String formatWireDate(DateTime value) {
  final utc = value.toUtc();
  return '${utc.year.toString().padLeft(4, '0')}-'
      '${utc.month.toString().padLeft(2, '0')}-'
      '${utc.day.toString().padLeft(2, '0')}';
}

/// Formats an instant as `YYYY-MM-DDTHH:MM:SSZ`, dropping fractions.
String formatWireInstant(DateTime value) {
  final utc = value.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${formatWireDate(utc)}T'
      '${two(utc.hour)}:${two(utc.minute)}:${two(utc.second)}Z';
}

/// Formats a UTC calendar day as `Month D, YYYY`, such as `January 20, 2027`.
String formatUtcLongDate(DateTime value) {
  final utc = value.toUtc();
  return '${_englishMonths[utc.month - 1]} ${utc.day}, ${utc.year}';
}

/// Formats a UTC month and year as `Month YYYY`, such as `January 2027`.
String formatUtcMonthYear(DateTime value) {
  final utc = value.toUtc();
  return '${_englishMonths[utc.month - 1]} ${utc.year}';
}
