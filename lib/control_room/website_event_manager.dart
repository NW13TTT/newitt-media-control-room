import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../backend/calendar_repository.dart';
import '../backend/control_room_repository.dart';
import '../backend/event_artwork_repository.dart';
import 'event_listing_validation.dart';
import 'media_picker.dart';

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
  'unverifiedBookingUrl': 'Wix booking URL (pending verification)',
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

  void _refresh() {
    final refreshed = _load();
    setState(() {
      records = refreshed;
    });
  }

  Future<void> _apply(Future<void> Function() action) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await action();
      if (mounted) _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The change could not be saved. Refresh and check website access and publication permissions.',
            ),
          ),
        );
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
    final repository = widget.repository;
    final artworkRepository = repository is WebsiteEventArtworkRepository
        ? repository as WebsiteEventArtworkRepository
        : null;
    final result = await Navigator.of(context).push<_EventDraft>(
      MaterialPageRoute(
        builder: (_) => _EventForm(
          initial: initial,
          canStageArtwork: artworkRepository != null,
        ),
      ),
    );
    if (!mounted || result == null) return;
    await _apply(() async {
      final content = result.content;
      if (result.artwork != null && artworkRepository != null) {
        content['internalArtworkPath'] = await artworkRepository
            .stageEventArtwork(widget.websiteId, result.artwork!);
      }
      await repository.saveWebsiteEvent(
        widget.websiteId,
        content,
        draft: duplicate ? null : event,
      );
    });
  }

  Future<void> _preview(ContentRecord event) async {
    final repository = widget.repository;
    final path = event.content['internalArtworkPath'];
    String? url;
    if (path is String && repository is WebsiteEventArtworkRepository) {
      try {
        url = await (repository as WebsiteEventArtworkRepository)
            .previewEventArtwork(widget.websiteId, path);
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('The private artwork could not be loaded.'),
            ),
          );
        }
      }
    }
    if (mounted) {
      await _showEventPreview(context, event.content, artworkUrl: url);
    }
  }

  Future<void> _setPublished(ContentRecord event, bool published) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(
          published ? 'Publish event listing?' : 'Unpublish event listing?',
        ),
        content: Text(
          published
              ? 'This publishes the event using the existing website permissions. Any Wix link entered here stays private pending verification. Checkout stays closed.'
              : 'This removes the listing from the public content feed and keeps its draft and booking records.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: Text(published ? 'Publish' : 'Unpublish'),
          ),
        ],
      ),
    );
    if (!mounted || accepted != true) return;
    await _apply(
      () => widget.repository.setWebsiteEventPublished(
        widget.websiteId,
        event,
        published: published,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Event Manager'),
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: busy ? null : _refresh,
          icon: const Icon(Icons.refresh),
        ),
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
          return const Center(
            child: Text(
              'Event listings could not be loaded. Check website access and refresh.',
            ),
          );
        }
        if (snapshot.data!.isEmpty) {
          return const Center(
            child: Text(
              'No managed event listings. Create an event to get started.',
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            for (final event in snapshot.data!)
              Card(
                child: ListTile(
                  title: Text('${event.content['title'] ?? 'Untitled event'}'),
                  subtitle: Text(
                    [
                      event.content['date'],
                      event.content['eventStatus'],
                      event.status,
                      if (event.content['capacity'] != null)
                        '${event.content['capacity']} listed places',
                    ].whereType<String>().join(' · '),
                  ),
                  onTap: busy ? null : () => _preview(event),
                  trailing: PopupMenuButton<String>(
                    enabled: !busy,
                    onSelected: (action) {
                      switch (action) {
                        case 'edit':
                          _edit(event);
                        case 'duplicate':
                          _edit(event, true);
                        case 'publish':
                          _setPublished(event, true);
                        case 'unpublish':
                          _setPublished(event, false);
                      }
                    },
                    itemBuilder: (_) => [
                      if (event.status == 'DRAFT') ...[
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('Edit draft'),
                        ),
                        if (event.content['eventStatus'] != 'Archived')
                          const PopupMenuItem(
                            value: 'publish',
                            child: Text('Publish listing'),
                          ),
                      ],
                      if (event.status == 'PUBLISHED')
                        const PopupMenuItem(
                          value: 'unpublish',
                          child: Text('Unpublish listing'),
                        ),
                      const PopupMenuItem(
                        value: 'duplicate',
                        child: Text('Duplicate as draft'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

Future<void> _showEventPreview(
  BuildContext context,
  Map<String, dynamic> data, {
  Uint8List? artwork,
  String? artworkUrl,
}) => showDialog<void>(
  context: context,
  builder: (dialog) => AlertDialog(
    title: Text('${data['title'] ?? 'Event preview'}'),
    content: SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('${data['eventStatus'] ?? 'Bookings opening soon'}'),
          if (artwork != null)
            Image.memory(
              artwork,
              height: 180,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Text('Artwork cannot be displayed.'),
            )
          else if (artworkUrl != null)
            Image.network(
              artworkUrl,
              height: 180,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) =>
                  const Text('Private artwork is unavailable.'),
            ),

          const SizedBox(height: 8),
          for (final field in {..._requiredFields, ..._optionalFields}.entries)
            if (field.key != 'title' && data[field.key] != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text('${field.value}\n${data[field.key]}'),
              ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(dialog),
        child: const Text('Close'),
      ),
    ],
  ),
);

class _EventDraft {
  const _EventDraft(this.content, this.artwork);
  final Map<String, dynamic> content;
  final Uint8List? artwork;
}

class _EventForm extends StatefulWidget {
  const _EventForm({required this.initial, required this.canStageArtwork});
  final Map<String, dynamic> initial;
  final bool canStageArtwork;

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
      ? widget.initial['eventStatus'] as String
      : 'Bookings opening soon';

  @override
  void dispose() {
    for (final controller in controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Uint8List? artwork;
  String? artworkName;
  bool pickingArtwork = false;

  Future<void> _pickArtwork() async {
    setState(() => pickingArtwork = true);
    try {
      final files = await pickMedia();
      if (!mounted || files.isEmpty) return;
      if (files.length != 1 || files.single.length > maxEventArtworkBytes) {
        throw const FormatException();
      }
      final bytes = await files.single.readBytes().timeout(
        const Duration(seconds: 30),
      );
      if (eventArtworkMimeType(bytes) == null) throw const FormatException();
      if (mounted) {
        setState(() {
          artwork = bytes;
          artworkName = files.single.name;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Choose one JPEG, PNG or WebP image up to 10 MiB.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => pickingArtwork = false);
    }
  }

  String _value(String key) => controllers[key]!.text.trim();

  String? _validate(String key, String value) {
    if (value.isEmpty) {
      return _requiredFields.containsKey(key) ? 'Required' : null;
    }
    if (['date', 'endDate', 'paymentDeadline'].contains(key)) {
      final date = parseEventDate(value);
      if (date == null) return 'Enter a valid date as YYYY-MM-DD';
      final start = parseEventDate(_value('date'));
      if (key == 'paymentDeadline' && start != null && date.isAfter(start)) {
        return 'Payment deadline must be on or before the start date';
      }
    }
    if (key == 'startTime' || key == 'endTime') {
      final date = _value(key == 'startTime' ? 'date' : 'endDate');
      if (!RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch(value)) {
        return 'Enter a valid time as HH:MM';
      }
      if (parseEventDate(date) != null &&
          parseUkEventTime(date, value) == null) {
        return 'Choose a time outside the 01:00 UK clock change';
      }
      final start = parseUkEventTime(_value('date'), _value('startTime'));
      final end = parseUkEventTime(_value('endDate'), _value('endTime'));
      if (key == 'endTime' &&
          start != null &&
          end != null &&
          !end.isAfter(start)) {
        return 'Finish must be after the start';
      }
    }
    if (['ticketPrice', 'deposit', 'balance'].contains(key)) {
      if (parseEventPricePence(value) == null) {
        return 'Enter pounds and up to two decimal places';
      }
      final ticket = parseEventPricePence(_value('ticketPrice'));
      final deposit = parseEventPricePence(_value('deposit'));
      final balance = parseEventPricePence(_value('balance'));
      if (ticket != null &&
          ((deposit ?? 0) > ticket || (balance ?? 0) > ticket)) {
        return 'Deposit and balance cannot exceed the ticket price';
      }
      if (ticket != null &&
          deposit != null &&
          balance != null &&
          deposit + balance != ticket) {
        return 'Deposit and balance must add up to the ticket price';
      }
    }
    if (key == 'unverifiedBookingUrl') {
      final url = Uri.tryParse(value);
      final host = url?.host.toLowerCase() ?? '';
      if (url == null ||
          url.scheme != 'https' ||
          url.userInfo.isNotEmpty ||
          host != 'lewismcdiarmid.wixsite.com' ||
          !RegExp(
            r'^/my-site-2/(service-page|booking-calendar|event-details)/[^/]+/?$',
          ).hasMatch(url.path)) {
        return 'Enter an event-specific link from the official Wix website';
      }
    }
    if (key == 'capacity' &&
        ((int.tryParse(value) ?? 0) < 1 ||
            (int.tryParse(value) ?? 0) > 100000)) {
      return 'Enter a whole number from 1 to 100000';
    }
    if (key == 'artworkUrl' || key == 'photoUrls') {
      final urls = value.split('\n').map((url) => Uri.tryParse(url.trim()));
      if (urls.any(
        (url) =>
            url == null ||
            url.scheme != 'https' ||
            url.host.isEmpty ||
            url.userInfo.isNotEmpty,
      )) {
        return 'Enter HTTPS image URLs';
      }
    }
    return null;
  }

  Map<String, dynamic> _data() => {
    ...widget.initial,
    for (final key in controllers.keys)
      key: _value(key).isEmpty ? null : _value(key),
    'eventType': _value('category').toLowerCase() == 'investigation'
        ? 'investigation'
        : 'public_event',
    'startsAt': parseUkEventTime(
      _value('date'),
      _value('startTime'),
    )!.toIso8601String(),
    'endsAt': parseUkEventTime(
      _value('endDate'),
      _value('endTime'),
    )!.toIso8601String(),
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
            const Text(
              'Save a draft before publishing. Ticket details are informational and do not open checkout.',
            ),
            for (final field in {
              ..._requiredFields,
              ..._optionalFields,
            }.entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: TextFormField(
                  controller: controllers[field.key],
                  decoration: InputDecoration(labelText: field.value),
                  maxLength: field.key == 'text' ? 10000 : 2048,
                  maxLines:
                      [
                        'text',
                        'photoUrls',
                        'requirements',
                        'instalments',
                      ].contains(field.key)
                      ? 3
                      : 1,
                  validator: (value) =>
                      _validate(field.key, value?.trim() ?? ''),
                ),
              ),
            if (widget.canStageArtwork) ...[
              OutlinedButton.icon(
                onPressed: pickingArtwork ? null : _pickArtwork,
                icon: const Icon(Icons.image_outlined),
                label: const Text('Choose private draft artwork'),
              ),
              Text(
                artworkName ??
                    'Artwork uploads privately when the draft is saved.',
              ),
            ],
            DropdownButtonFormField<String>(
              initialValue: status,
              decoration: const InputDecoration(labelText: 'Listing status'),
              items: [
                for (final value in _eventStatuses)
                  DropdownMenuItem(value: value, child: Text(value)),
              ],
              onChanged: (value) => setState(() => status = value!),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  _showEventPreview(context, _data(), artwork: artwork);
                }
              },
              child: const Text('Preview listing'),
            ),
            FilledButton(
              onPressed: () {
                if (form.currentState!.validate()) {
                  Navigator.pop(context, _EventDraft(_data(), artwork));
                }
              },
              child: const Text('Save draft'),
            ),
          ],
        ),
      ),
    ),
  );
}
