import 'package:flutter_test/flutter_test.dart';
import 'package:newitt_media_control_room/control_room/booking_attendee_export.dart';

void main() {
  test(
    'exports only selected reservation fields and protects spreadsheet cells',
    () {
      final csv = bookingAttendeeCsv([
        {
          'reference': 'RES-1',
          'customer': ' =1+1, "Guest"',
          'email': 'private@example.com',
          'places': 2,
          'status': 'CONFIRMED',
          'paid_pence': 3500,
        },
      ]);
      expect(csv, contains('"RES-1","\' =1+1, ""Guest""","2","CONFIRMED"'));
      expect(csv, isNot(contains('private@example.com')));
      expect(csv, isNot(contains('3500')));
    },
  );
}
