import 'package:flutter_test/flutter_test.dart';
import 'package:newitt_media_control_room/control_room/event_listing_validation.dart';

void main() {
  test('UK winter and summer event times convert to UTC', () {
    expect(
      parseUkEventTime('2027-02-27', '19:00'),
      DateTime.utc(2027, 2, 27, 19),
    );
    expect(
      parseUkEventTime('2027-06-25', '09:00'),
      DateTime.utc(2027, 6, 25, 8),
    );
  });

  test('nonexistent and ambiguous UK clock-change times are rejected', () {
    expect(parseUkEventTime('2027-03-28', '01:30'), isNull);
    expect(parseUkEventTime('2027-10-31', '01:30'), isNull);
    expect(
      parseUkEventTime('2027-03-28', '02:00'),
      DateTime.utc(2027, 3, 28, 1),
    );
    expect(
      parseUkEventTime('2027-10-31', '02:00'),
      DateTime.utc(2027, 10, 31, 2),
    );
  });

  test('overnight durations use actual elapsed time across a clock change', () {
    final start = parseUkEventTime('2027-03-27', '23:00')!;
    final end = parseUkEventTime('2027-03-28', '03:00')!;
    expect(end.difference(start), const Duration(hours: 3));
  });

  test('normalised invalid dates and invalid times are rejected', () {
    expect(parseEventDate('2027-02-29'), isNull);
    expect(parseEventDate('2028-02-29'), DateTime.utc(2028, 2, 29));
    expect(parseEventDate('2027-2-1'), isNull);
    expect(parseUkEventTime('2027-02-27', '24:00'), isNull);
  });

  test('prices use exact pence and reject invalid formats', () {
    expect(parseEventPricePence('35'), 3500);
    expect(parseEventPricePence('15.5'), 1550);
    expect(parseEventPricePence('19.50'), 1950);
    expect(
      parseEventPricePence('19.50')! + parseEventPricePence('15.50')!,
      3500,
    );
    expect(parseEventPricePence('-10'), isNull);
    expect(parseEventPricePence('1.999'), isNull);
    expect(parseEventPricePence('£10'), isNull);
  });
}
