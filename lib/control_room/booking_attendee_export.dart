/// Exports one row per reservation. The source report only names the lead guest.
String bookingAttendeeCsv(Iterable<Map<String, dynamic>> bookings) {
  String cell(Object? value) {
    final text = value?.toString() ?? '';
    // Keep customer-supplied values from becoming spreadsheet formulas.
    final safe = RegExp(r'^\s*[=+@\-\t\r\n]').hasMatch(text) ? "'$text" : text;
    return '"${safe.replaceAll('"', '""')}"';
  }

  return [
    'Booking reference,Lead guest,Places,Status',
    for (final row in bookings)
      [
        row['reference'],
        row['customer'],
        row['places'],
        row['status'],
      ].map(cell).join(','),
  ].join('\r\n');
}
