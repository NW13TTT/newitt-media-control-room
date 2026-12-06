import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:newitt_media_control_room/backend/calendar_repository.dart';
import 'package:newitt_media_control_room/backend/control_room_repository.dart';
import 'package:newitt_media_control_room/control_room/website_event_manager.dart';

class _FixtureEvents implements WebsiteEventRepository {
  final List<ContentRecord> events = [];

  @override
  Future<List<ContentRecord>> listWebsiteEvents(String websiteId) async =>
      events.where((event) => event.websiteId == websiteId).toList();

  @override
  Future<void> saveWebsiteEvent(
    String websiteId,
    Map<String, dynamic> content, {
    ContentRecord? draft,
  }) async {
    if (draft != null) events.remove(draft);
    events.add(
      ContentRecord(
        id: draft?.id ?? 'synthetic-event',
        websiteId: websiteId,
        contentKey: draft?.contentKey ?? 'event-synthetic',
        content: content,
        updatedAt: DateTime.utc(2026),
        status: 'DRAFT',
      ),
    );
  }

  @override
  Future<void> setWebsiteEventPublished(
    String websiteId,
    ContentRecord event, {
    required bool published,
  }) async {
    expect(event.websiteId, websiteId);
    events[events.indexOf(event)] = ContentRecord(
      id: event.id,
      websiteId: websiteId,
      contentKey: event.contentKey,
      content: event.content,
      updatedAt: event.updatedAt,
      status: published ? 'PUBLISHED' : 'DRAFT',
    );
  }
}

void main() {
  testWidgets('fixture event previews, saves, publishes and closes safely', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 2600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _FixtureEvents();
    await tester.pumpWidget(
      MaterialApp(
        home: WebsiteEventManager(
          websiteId: 'synthetic-site',
          repository: repository,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create event'));
    await tester.pumpAndSettle();

    for (final field in {
      'Event name': 'Synthetic overnight event',
      'Event category': 'Investigation',
      'Venue': 'Fixture Hall',
      'Full address': 'Fixture address',
      'Start date (YYYY-MM-DD)': '2027-06-25',
      'Start time (HH:MM, UK time)': '19:00',
      'Finish date (YYYY-MM-DD)': '2027-06-26',
      'Finish time (HH:MM, UK time)': '02:00',
      'Event description': 'Isolated test event',
      'Ticket price (£)': '35',
      'Deposit (£)': '15',
      'Outstanding balance (£)': '20',
      'Ticket capacity': '25',
    }.entries) {
      final finder = find.widgetWithText(TextFormField, field.key);
      await tester.ensureVisible(finder);
      await tester.enterText(finder, field.value);
    }

    await tester.ensureVisible(find.text('Preview listing'));
    await tester.tap(find.text('Preview listing'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(repository.events, isEmpty);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save draft'));
    await tester.pumpAndSettle();
    expect(
      repository.events.single.content['startsAt'],
      '2027-06-25T18:00:00.000Z',
    );
    expect(repository.events.single.status, 'DRAFT');

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish listing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Publish'));
    await tester.pumpAndSettle();
    expect(repository.events.single.status, 'PUBLISHED');
    expect(
      repository.events.single.content['eventStatus'],
      'Bookings opening soon',
    );

    await tester.tap(find.byType(PopupMenuButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unpublish listing'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unpublish'));
    await tester.pumpAndSettle();
    expect(repository.events.single.status, 'DRAFT');
  });
}
