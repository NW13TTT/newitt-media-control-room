import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newitt_media_control_room/backend/calendar_repository.dart';
import 'package:newitt_media_control_room/backend/control_room_repository.dart';
import 'package:newitt_media_control_room/control_room/website_calendar_screen.dart';

void main() {
  testWidgets('sets capacity and adds an unpaid booking without email', (
    tester,
  ) async {
    final repository = _CalendarRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: WebsiteCalendarScreen(
          websiteId: 'website',
          websiteName: 'Essex Paranormal',
          repository: repository,
          initialMonth: DateTime.utc(2027, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fixture event'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Set capacity'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Total places'),
      '2',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add manual booking'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Lead guest'),
      'Fixture guest',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repository.bookings.single.email, '');
    expect(find.text('Fixture guest'), findsOneWidget);
    expect(find.textContaining('1 confirmed places / 2 total'), findsOneWidget);
  });
}

class _CalendarRepository
    implements WebsiteCalendarRepository, StaffEventBookingRepository {
  int? capacity;
  final bookings = <CalendarBooking>[];

  @override
  Future<WebsiteCalendarData> loadWebsiteCalendar(String websiteId) async {
    return WebsiteCalendarData(
      content: [
        ContentRecord(
          id: 'event',
          websiteId: websiteId,
          contentKey: 'event',
          content: const {
            'recordType': 'event',
            'title': 'Fixture event',
            'date': '2027-01-15',
          },
          status: 'PUBLISHED',
          updatedAt: null,
        ),
      ],
      capacity: {'event': ?capacity},
      bookings: List.of(bookings),
    );
  }

  @override
  Future<void> setEventCapacity(
    String websiteId,
    String eventId,
    int capacity,
  ) async {
    expect(websiteId, 'website');
    expect(eventId, 'event');
    this.capacity = capacity;
  }

  @override
  Future<String> createEventBooking(
    String websiteId,
    String eventId, {
    required String name,
    required String email,
    required int places,
  }) async {
    expect(websiteId, 'website');
    expect(eventId, 'event');
    bookings.add(
      CalendarBooking(
        reference: 'reference',
        eventId: eventId,
        customer: name,
        email: email,
        places: places,
        status: 'CONFIRMED',
        payment: 'UNPAID',
      ),
    );
    return 'reference';
  }
}
