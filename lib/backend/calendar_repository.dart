import 'control_room_repository.dart';

class CalendarBooking {
  const CalendarBooking({
    required this.reference,
    required this.eventId,
    required this.customer,
    required this.email,
    required this.places,
    required this.status,
    required this.payment,
  });

  final String reference;
  final String eventId;
  final String customer;
  final String email;
  final int places;
  final String status;
  final String payment;
}

class WebsiteCalendarData {
  const WebsiteCalendarData({
    required this.content,
    required this.capacity,
    required this.bookings,
  });

  final List<ContentRecord> content;
  final Map<String, int> capacity;
  final List<CalendarBooking> bookings;
}

abstract interface class WebsiteCalendarRepository {
  Future<WebsiteCalendarData> loadWebsiteCalendar(String websiteId);
}

abstract interface class StaffEventBookingRepository {
  Future<void> setEventCapacity(String websiteId, String eventId, int capacity);

  Future<String> createEventBooking(
    String websiteId,
    String eventId, {
    required String name,
    required String email,
    required int places,
  });
}

abstract interface class AlcesterBookingRepository {
  Future<Map<String, dynamic>?> loadAlcesterBookings(String websiteId);
  Future<Map<String, dynamic>?> saveAlcesterPolicy(
    String websiteId, {
    required int capacity,
    required bool enabled,
    required bool instalments,
    int? minimumPence,
  });
}

abstract interface class WebsiteEventRepository {
  Future<List<ContentRecord>> listWebsiteEvents(String websiteId);

  Future<void> saveWebsiteEvent(
    String websiteId,
    Map<String, dynamic> content, {
    ContentRecord? draft,
  });

  Future<void> setWebsiteEventPublished(
    String websiteId,
    ContentRecord event, {
    required bool published,
  });
}
