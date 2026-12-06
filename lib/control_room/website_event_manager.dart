import 'package:flutter/material.dart';

import '../backend/calendar_repository.dart';
import '../backend/control_room_repository.dart';

const _requiredFields = {
  'title': 'Event name',
  'category': 'Event category',
  'venue': 'Venue',
  'address': 'Full address',
  'date': 'Start date (YYYY-MM-DD)',
  'startTime': 'Start time (HH:MM, UK time)',
  'endDate': 'Finish date (YYYY-MM-DD)',
  'endTime': 'Finish time (HH:MM, UK time)',
  'text': 'Event description',
};

const _optionalFields = {
  'artworkUrl': 'Promotional artwork (HTTPS URL)',
  'photoUrls': 'Additional photographs (one HTTPS URL per line)',
  'ageRestriction': 'Age restrictions',
  'requirements': 'Attendee requirements',
  'ticketPrice': 'Ticket price (£)',
  'deposit': 'Deposit (£)',
  'balance': 'Outstanding balance (£)',
  'instalments': 'Instalment arrangements',
  'paymentDeadline': 'Final payment deadline (YYYY-MM-DD)',
  'capacity': 'Ticket capacity',
};

const _eventStatuses = [
  'Coming soon',
  'Bookings opening soon',
  'Bookings closed',
  'Cancelled',
  'Archived',
];

class WebsiteEventManager extends StatefulWidget {
  const WebsiteEventManager({
    super.key,
    required this.websiteId,
    required this.repository,
  });

  final String websiteId;
  final WebsiteEventRepository repository;

  @override
  State<WebsiteEventManager> createState() => _WebsiteEventManagerState();
}

class _WebsiteEventManagerState extends State<WebsiteEventManager> {
  late Future<List<ContentRecord>> records = _load();
  bool busy = false;

  Future<List<ContentRecord>> _load() =>
      widget.repository.listWebsiteEvents(widget.websiteId);

  Future<void> _apply(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      if (mounted) setState(() => records = _load());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('The change could not be saved. Refresh and check website access and publication permissions.'),
        ));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _edit([ContentRecord? event, bool duplicate = false]) async {
    final initial = <String, dynamic>{...?event?.content};
    if (duplicate) {
      initial['title'] = '${initial['title'] ?? ''} (copy)';
      initial['eventStatus'] = 'Bookings opening soon';
    }
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(builder: (_) => _EventForm(initial: initial)),
    );
    if (!mounted || result == null) return;
    await _apply(() => widget.repository.saveWebsiteEvent(
      widget.websiteId, result, draft: duplicate ? null : event,
    ));
  }

  Future<void> _setPublished(ContentRecord event, bool published) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(published ? 'Publish event listing?' : 'Unpublish event listing?'),
        content: Text(published
            ? 'This submits the listing for publication using the existing website permissions. Checkout stays closed.'
            : 'This removes the listing from the public content feed and keeps its draft and booking records.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialog, false), child: const Text('Back')),
          FilledButton(onPressed: () => Navigator.pop(dialog, true), child: Text(published ? 'Publish' : 'Unpublish')),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    await _apply(() => widget.repository.setWebsiteEventPublished(
      widget.websiteId, event, published: published,
    ));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Event Manager'),
      actions: [
        IconButton(tooltip: 'Refresh', onPressed: busy ? null : () => setState(() => records = _load()), icon: const Icon(Icons.refresh)),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: busy ? null : () => _edit(),
      icon: const Icon(Icons.add),
      label: const Text('Create event'),
    ),
    body: FutureBuilder<List<ContentRecord>>(
      future: records,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return const Center(child: Text('Event listings could not be loaded. Check website access and refresh.'));
        }
        if (snapshot.data!.isEmpty) {
          return const Center(child: Text('No managed event listings. Create an event to get started.'));
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            for (final event in snapshot.data!)
              Card(child: ListTile(
                title: Text('${event.content['title'] ?? 'Untitled event'}'),
                subtitle: Text([
                  event.content['date'],
                  event.content['eventStatus'],
                  event.status,
                ].whereType<String>().join(' · ')),
                onTap: busy ? null : () => _showEventPreview(context, event.content),
                trailing: PopupMenuButton<String>(
                  enabled: !busy,
                  onSelected: (action) {
                    switch (action) {
                      case 'edit': _edit(event);
                      case 'duplicate': _edit(event, true);
                      case 'publish': _setPublished(event, true);
                      case 'unpublish': _setPublished(event, false);
                    }
                  },
                  itemBuilder: (_) => [
                    if (event.status == 'DRAFT') ...[
                      const PopupMenuItem(value: 'edit', child: Text('Edit draft')),
                      if (event.content['eventStatus'] != 'Archived')
                        const PopupMenuItem(value: 'publish', child: Text('Publish listing')),
                    ],
                    if (event.status == 'PUBLISHED')
                      const PopupMenuItem(value: 'unpublish', child: Text('Unpublish listing')),
                    const PopupMenuItem(value: 'duplicate', child: Text('Duplicate as draft')),
                  ],
                ),
              )),
          ],
        );
      },
    ),
  );
}

Future<void> _showEventPreview(BuildContext context, Map<String, dynamic> data) =>
    showDialog<void>(context: context, builder: (dialog) => AlertDialog(
      title: Text('${data['title'] ?? 'Event preview'}'),
      content: SingleChildScrollView(child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${data['eventStatus'] ?? 'Bookings opening soon'}'),
          const SizedBox(height: 8),
          for (final field in {..._requiredFields, ..._optionalFields}.entries)
            if (field.key != 'title' && data[field.key] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('${field.value}\n${data[field.key]}'),
              ),
        ],
      )),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: const Text('Close'))],
    ));

class _EventForm extends StatefulWidget {
  const _EventForm({required this.initial});
  final Map<String, dynamic> initial;

  @override
  State<_EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<_EventForm> {
  final form = GlobalKey<FormState>();
  late final controllers = {
    for (final key in [..._requiredFields.keys, ..._optionalFields.keys])
      key: TextEditingController(text: '${widget.initial[key] ?? ''}'),
  };
  late String status = _eventStatuses.contains(widget.initial['eventStatus'])
      ? widget.initial['eventStatus'] as String : 'Bookings opening soon';

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  String _value(String key) => controllers[key]!.text.trim();

  DateTime? _date(String input) {
    final parsed = DateTime.tryParse('${input}T00:00:00Z');
    return parsed?.toIso8601String().split('T').first == input ? parsed : null;
  }

  String? _validate(String key, String value) {
    if (value.isEmpty) return _requiredFields.containsKey(key) ? 'Required' : null;
    if (['date', 'endDate', 'paymentDeadline'].contains(key) && _date(value) == null) {
      return 'Enter a valid date as YYYY-MM-DD';
    }
    if (['startTime', 'endTime'].contains(key) &&
        !RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(value)) {
      return 'Enter a valid time as HH:MM';
    }
    if (key == 'endTime' &&
        '${_value('endDate')}T$value'.compareTo('${_value('date')}T${_value('startTime')}') <= 0) {
      return 'Finish must be after the start';
    }
    if (['ticketPrice', 'deposit', 'balance'].contains(key) &&
        !RegExp(r'^\d{1,6}(\.\d{1,2})?$').hasMatch(value)) {
      return 'Enter pounds and up to two decimal places';
    }
    if (key == 'capacity' && ((int.tryParse(value) ?? 0) < 1 || (int.tryParse(value) ?? 0) > 100000)) {
      return 'Enter a whole number from 1 to 100000';
    }
    if (key == 'artworkUrl' || key == 'photoUrls') {
      final urls = value.split('\n').map((url) => Uri.tryParse(url.trim()));
      if (urls.any((url) => url == null || url.scheme != 'https' || url.host.isEmpty || url.userInfo.isNotEmpty)) {
        return 'Enter HTTPS image URLs';
      }
    }
    return null;
  }

  Map<String, dynamic> _data() => {
    ...widget.initial,
    for (final key in controllers.keys) key: _value(key).isEmpty ? null : _value(key),
    'eventType': _value('category').toLowerCase() == 'investigation' ? 'investigation' : 'public_event',
    'eventStatus': status,
    'visibility': status == 'Archived' ? 'private' : 'public',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Event draft')),
    body: SafeArea(
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Text('Save a draft before publishing. Ticket details are informational and do not open checkout.'),
            for (final field in {..._requiredFields, ..._optionalFields}.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: TextFormField(
                  controller: controllers[field.key],
                  decoration: InputDecoration(labelText: field.value),
                  maxLength: field.key == 'text' ? 10000 : 2048,
                  maxLines: ['text', 'photoUrls', 'requirements', 'instalments'].contains(field.key) ? 3 : 1,
                  validator: (value) => _validate(field.key, value?.trim() ?? ''),
                ),
              ),
            DropdownButtonFormField<String>(
              initialValue: status,
              decoration: const InputDecoration(labelText: 'Listing status'),
              items: [for (final value in _eventStatuses) DropdownMenuItem(value: value, child: Text(value))],
              onChanged: (value) => setState(() => status = value!),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () { if (form.currentState!.validate()) _showEventPreview(context, _data()); },
              child: const Text('Preview listing'),
            ),
            FilledButton(
              onPressed: () { if (form.currentState!.validate()) Navigator.pop(context, _data()); },
              child: const Text('Save draft'),
            ),
          ],
        ),
      ),
    ),
  );
}
