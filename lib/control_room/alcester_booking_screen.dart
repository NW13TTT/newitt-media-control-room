import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../backend/calendar_repository.dart';
import 'booking_attendee_export.dart';

class AlcesterBookingScreen extends StatefulWidget {
  const AlcesterBookingScreen({
    super.key,
    required this.websiteId,
    required this.repository,
  });

  final String websiteId;
  final AlcesterBookingRepository repository;

  @override
  State<AlcesterBookingScreen> createState() => _AlcesterBookingScreenState();
}

class _AlcesterBookingScreenState extends State<AlcesterBookingScreen> {
  final capacity = TextEditingController();
  final minimum = TextEditingController();
  Map<String, dynamic>? report;
  bool enabled = false;
  bool instalments = false;
  bool loading = true;
  String? error;
  String query = '';
  bool exporting = false;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    capacity.dispose();
    minimum.dispose();
    super.dispose();
  }

  Future<void> refresh({bool save = false}) async {
    if (save && (enabled || (int.tryParse(capacity.text.trim()) ?? 0) <= 0)) {
      setState(() => error = 'Enter a positive capacity for closed bookings.');
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = save
          ? await widget.repository.saveAlcesterPolicy(
              widget.websiteId,
              capacity: int.parse(capacity.text.trim()),
              enabled: false,
              instalments: instalments,
              minimumPence: int.tryParse(minimum.text),
            )
          : await widget.repository.loadAlcesterBookings(widget.websiteId);
      if (!mounted) return;
      final policy = data?['policy'] as Map?;
      setState(() {
        report = data;
        capacity.text = data?['capacity']?.toString() ?? '';
        minimum.text = policy?['minimum_instalment_pence']?.toString() ?? '';
        enabled = policy?['enabled'] == true;
        instalments = policy?['instalments_enabled'] == true;
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => error = 'Could not load or save Alcester settings. Check access and capacity.',
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String money(Object? pence) =>
      '£${((pence as num? ?? 0) / 100).toStringAsFixed(2)}';

  Future<void> _export(List<Map<String, dynamic>> bookings) async {
    setState(() => exporting = true);
    try {
      await FilePicker.saveFile(
        fileName: 'alcester-reservations.csv',
        bytes: Uint8List.fromList(utf8.encode(bookingAttendeeCsv(bookings))),
        mimeType: 'text/csv',
      );
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The export could not be saved.')),
        );
      }
    } finally {
      if (mounted) setState(() => exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookings = [
      for (final row in report?['bookings'] as List? ?? const [])
        if (row is Map) Map<String, dynamic>.from(row),
    ];
    final visible = bookings
        .where(
          (row) => ['reference', 'customer'].any(
            (key) => (row[key]?.toString().toLowerCase() ?? '').contains(query),
          ),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(
        title: const Text('Alcester Town Hall bookings'),
        actions: [
          IconButton(
            onPressed: loading ? null : () => refresh(),
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh bookings',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text('27–28 February 2027 · Europe/London'),
          if (loading) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          if (!loading && report == null && error == null)
            const Text(
              'The Alcester investigation has no published booking record.',
            ),
          if (report != null) ...[
            Text(
              '${report!['reserved']} reserved · ${report!['remaining'] ?? '—'} available',
            ),
            TextField(
              controller: capacity,
              enabled: !loading,
              decoration: const InputDecoration(
                labelText: 'Maximum ticket capacity',
              ),
              keyboardType: TextInputType.number,
            ),
            Text(
              enabled
                  ? 'Checkout is enabled by the server. Contact the site administrator before changing capacity.'
                  : 'Checkout is closed. Capacity changes do not open it.',
            ),
            FilledButton(
              onPressed: loading || enabled ? null : () => refresh(save: true),
              child: const Text('Save closed booking capacity'),
            ),
            const SizedBox(height: 16),
            TextField(
              decoration: const InputDecoration(
                labelText: 'Search booking reference or lead guest',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (value) =>
                  setState(() => query = value.trim().toLowerCase()),
            ),
            OutlinedButton.icon(
              onPressed: visible.isEmpty || loading || exporting
                  ? null
                  : () => _export(visible),
              icon: const Icon(Icons.download_outlined),
              label: const Text('Export shown reservations as CSV'),
            ),
            if (visible.isEmpty) const Text('No matching reservations.'),
            for (final booking in visible)
              ExpansionTile(
                title: Text(booking['customer'].toString()),
                subtitle: Text(
                  '${booking['email']} · ${booking['places']} places · ${booking['status']}'
                  '\n${money(booking['paid_pence'])} paid · ${money(booking['outstanding_pence'])} outstanding'
                  '${booking['overdue'] == true ? ' · Overdue' : ''}',
                ),
                children: [
                  ListTile(title: Text('Reference ${booking['reference']}')),
                  for (final payment in booking['payments'] as List)
                    ListTile(
                      title: Text(
                        '${payment['kind']} · ${money(payment['amount_pence'])}',
                      ),
                      subtitle: Text(payment['status'].toString()),
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }
}
