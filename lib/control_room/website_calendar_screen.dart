import 'package:flutter/material.dart';

import '../backend/calendar_repository.dart';
import '../backend/control_room_repository.dart';

class WebsiteCalendarScreen extends StatefulWidget {
  const WebsiteCalendarScreen({
    super.key,
    required this.websiteId,
    required this.websiteName,
    required this.repository,
    this.initialMonth,
  });

  final String websiteId;
  final String websiteName;
  final WebsiteCalendarRepository repository;
  final DateTime? initialMonth;

  @override
  State<WebsiteCalendarScreen> createState() => _WebsiteCalendarScreenState();
}

class _WebsiteCalendarScreenState extends State<WebsiteCalendarScreen> {
  late final DateTime today = widget.initialMonth ?? DateTime.now();
  late DateTime month = DateTime.utc(today.year, today.month);
  late Future<WebsiteCalendarData> data = _load();

  Future<WebsiteCalendarData> _load() =>
      widget.repository.loadWebsiteCalendar(widget.websiteId);

  void changeMonth(int offset) =>
      setState(() => month = DateTime.utc(month.year, month.month + offset));

  void refresh() {
    final refreshed = _load();
    setState(() {
      data = refreshed;
    });
  }

  Future<void> _manageBooking(
    StaffEventBookingRepository repository,
    _CalendarEvent event, {
    int? capacity,
    required bool changeCapacity,
  }) async {
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _BookingForm(
        title: changeCapacity ? 'Set event capacity' : 'Add manual booking',
        changeCapacity: changeCapacity,
        capacity: capacity,
        save: (name, email, places) async {
          if (changeCapacity) {
            await repository.setEventCapacity(
              widget.websiteId,
              event.id,
              places,
            );
            return;
          }
          await repository.createEventBooking(
            widget.websiteId,
            event.id,
            name: name,
            email: email,
            places: places,
          );
        },
      ),
    );
    if (mounted && saved == true) refresh();
  }

  @override
  Widget build(BuildContext context) {
    final localizations = MaterialLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.websiteName} calendar'),
        actions: [
          IconButton(
            onPressed: refresh,
            tooltip: 'Refresh calendar',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 12, 18, 0),
              child: Text(
                'Event dates use Europe/London. Booking details are private.',
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  onPressed: () => changeMonth(-1),
                  tooltip: 'Previous month',
                  icon: const Icon(Icons.chevron_left),
                ),
                Text(localizations.formatMonthYear(month)),
                IconButton(
                  onPressed: () => changeMonth(1),
                  tooltip: 'Next month',
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
            Expanded(
              child: FutureBuilder<WebsiteCalendarData>(
                future: data,
                builder: (context, snapshot) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snapshot.hasError) {
                    return Center(
                      child: TextButton(
                        onPressed: refresh,
                        child: const Text('Calendar unavailable. Retry'),
                      ),
                    );
                  }
                  final records = snapshot.data!;
                  final next = DateTime.utc(month.year, month.month + 1);
                  final events =
                      records.content
                          .map(_CalendarEvent.fromContent)
                          .whereType<_CalendarEvent>()
                          .where(
                            (record) =>
                                record.start.isBefore(next) &&
                                !record.end.isBefore(month),
                          )
                          .toList()
                        ..sort((a, b) => a.start.compareTo(b.start));
                  if (events.isEmpty) {
                    return const Center(
                      child: Text('No calendar entries this month.'),
                    );
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: events.length,
                    itemBuilder: (context, index) {
                      final event = events[index];
                      final bookings = records.bookings
                          .where((row) => row.eventId == event.id)
                          .toList();
                      final booked = bookings
                          .where((item) => item.status == 'CONFIRMED')
                          .fold(0, (sum, row) => sum + row.places);
                      final capacity = records.capacity[event.id];
                      final repository = widget.repository;
                      final staffRepository =
                          repository is StaffEventBookingRepository
                          ? repository as StaffEventBookingRepository
                          : null;
                      final dates = [
                        localizations.formatShortDate(event.start),
                        if (event.start != event.end)
                          localizations.formatShortDate(event.end),
                      ].join(' – ');
                      final status = [
                        dates,
                        event.kind,
                        event.status,
                        if (capacity != null)
                          '$booked confirmed places / $capacity total',
                        if (capacity != null && booked >= capacity) 'Sold out',
                      ].join(' · ');
                      return Card(
                        child: ExpansionTile(
                          key: PageStorageKey(event.id),
                          title: Text(event.title),
                          subtitle: Text(status),
                          children: [
                            if (event.canManageBookings &&
                                staffRepository != null)
                              Wrap(
                                spacing: 8,
                                children: [
                                  TextButton(
                                    onPressed: () => _manageBooking(
                                      staffRepository,
                                      event,
                                      capacity: capacity,
                                      changeCapacity: true,
                                    ),
                                    child: const Text('Set capacity'),
                                  ),
                                  FilledButton(
                                    onPressed:
                                        capacity == null || booked >= capacity
                                        ? null
                                        : () => _manageBooking(
                                            staffRepository,
                                            event,
                                            changeCapacity: false,
                                          ),
                                    child: const Text('Add manual booking'),
                                  ),
                                ],
                              ),
                            if (bookings.isEmpty)
                              const ListTile(title: Text('No booking records')),
                            for (final booking in bookings)
                              ListTile(
                                title: Text(booking.customer),
                                subtitle: Text(
                                  '${booking.reference}\n${booking.email}\n'
                                  '${booking.places} places · ${booking.status} · ${booking.payment}',
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CalendarEvent {
  const _CalendarEvent(
    this.id,
    this.title,
    this.start,
    this.end,
    this.kind,
    this.status,
    this.canManageBookings,
  );

  final String id;
  final String title;
  final DateTime start;
  final DateTime end;
  final String kind;
  final String status;
  final bool canManageBookings;

  static _CalendarEvent? fromContent(ContentRecord record) {
    final data = record.content;
    final recordType = data['recordType'] ?? data['section'];
    if (![
      'event',
      'events',
      'investigation',
      'appointment',
      'convention',
    ].contains(recordType)) {
      return null;
    }
    final start = _date(data['date']);
    if (start == null) return null;
    final end = _date(data['endDate']) ?? start;
    final type = data['eventType'] ?? recordType;
    final kind = switch (type) {
      'private' => 'Private investigation',
      'appointment' => 'Internal appointment',
      'convention' => 'Convention',
      'promotion' => 'Announcement',
      'investigation' => 'Investigation',
      _ => 'Public event',
    };
    final title = data['title']?.toString().trim();
    return _CalendarEvent(
      record.id,
      title == null || title.isEmpty ? record.contentKey : title,
      start,
      end.isBefore(start) ? start : end,
      kind,
      data['eventStatus']?.toString() ?? record.status,
      record.status == 'PUBLISHED' &&
          ['event', 'events'].contains(recordType) &&
          !['Cancelled', 'Archived'].contains(data['eventStatus']),
    );
  }

  static DateTime? _date(dynamic value) {
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return null;
    }
    final date = DateTime.tryParse('${value}T00:00:00Z');
    return date?.toIso8601String().split('T').first == value ? date : null;
  }
}

class _BookingForm extends StatefulWidget {
  const _BookingForm({
    required this.title,
    required this.changeCapacity,
    required this.capacity,
    required this.save,
  });

  final String title;
  final bool changeCapacity;
  final int? capacity;
  final Future<void> Function(String name, String email, int places) save;

  @override
  State<_BookingForm> createState() => _BookingFormState();
}

class _BookingFormState extends State<_BookingForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  late final _places = TextEditingController(
    text: widget.changeCapacity ? widget.capacity?.toString() : '1',
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _places.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(
        _name.text.trim(),
        _email.text.trim(),
        int.parse(_places.text.trim()),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = 'Save could not be confirmed. Close and refresh the calendar before retrying.';
      });
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!widget.changeCapacity) ...[
                const Text(
                  'The booking will be recorded as confirmed and unpaid.',
                ),
                TextFormField(
                  controller: _name,
                  enabled: !_saving,
                  maxLength: 200,
                  decoration: const InputDecoration(labelText: 'Lead guest'),
                  validator: (value) => value!.trim().isEmpty
                      ? 'Enter the lead guest name.'
                      : null,
                ),
                TextFormField(
                  controller: _email,
                  enabled: !_saving,
                  maxLength: 254,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email (optional)',
                  ),
                ),
              ],
              TextFormField(
                controller: _places,
                enabled: !_saving,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: widget.changeCapacity ? 'Total places' : 'Places',
                ),
                validator: (value) {
                  final places = int.tryParse(value!.trim());
                  return places == null || places < 1 || places > 2147483647
                      ? 'Enter a valid number of places.'
                      : null;
                },
              ),
              if (_error != null) Text(_error!),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Close'),
        ),
        FilledButton(
          onPressed: _saving || _error != null ? null : _save,
          child: const Text('Save'),
        ),
      ],
    ),
  );
}
