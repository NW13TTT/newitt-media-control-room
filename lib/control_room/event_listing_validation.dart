/// Validates and converts an unambiguous Europe/London event time to UTC.
/// UK clocks change at 01:00 UTC on the last Sundays in March and October.
DateTime? parseUkEventTime(String date, String time) {
  final day = parseEventDate(date);
  if (day == null ||
      !RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(time)) {
    return null;
  }

  final hour = int.parse(time.substring(0, 2));
  final minute = int.parse(time.substring(3));
  DateTime lastSunday(int month) {
    final last = DateTime.utc(day.year, month + 1, 0);
    return last.subtract(Duration(days: last.weekday % 7));
  }

  final spring = lastSunday(3);
  final autumn = lastSunday(10);
  if ((day == spring || day == autumn) && hour == 1) return null;

  final local = day.add(Duration(hours: hour, minutes: minute));
  final inSummerTime =
      !local.isBefore(spring.add(const Duration(hours: 2))) &&
      local.isBefore(autumn.add(const Duration(hours: 1)));
  return inSummerTime ? local.subtract(const Duration(hours: 1)) : local;
}

DateTime? parseEventDate(String input) {
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(input)) return null;
  final parsed = DateTime.tryParse('${input}T00:00:00Z');
  return parsed?.toIso8601String().split('T').first == input ? parsed : null;
}

int? parseEventPricePence(String value) {
  if (!RegExp(r'^\d{1,6}(\.\d{1,2})?$').hasMatch(value)) return null;
  final parts = value.split('.');
  final pennies = parts.length == 2 ? int.parse(parts[1].padRight(2, '0')) : 0;
  return int.parse(parts[0]) * 100 + pennies;
}
