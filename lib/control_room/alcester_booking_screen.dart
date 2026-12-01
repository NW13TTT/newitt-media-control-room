import 'package:flutter/material.dart';

import '../backend/calendar_repository.dart';

class AlcesterBookingScreen extends StatefulWidget {
  const AlcesterBookingScreen(
      {super.key, required this.websiteId, required this.repository});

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
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final data = save
          ? await widget.repository.saveAlcesterPolicy(widget.websiteId,
              capacity: int.parse(capacity.text),
              enabled: enabled,
              instalments: instalments,
              minimumPence: int.tryParse(minimum.text))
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
      if (mounted) setState(() => error = 'Could not load or save Alcester settings. Check access and capacity.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String money(Object? pence) =>
      '£${((pence as num? ?? 0) / 100).toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    final bookings = report?['bookings'] as List? ?? const [];
    return Scaffold(
      appBar: AppBar(title: const Text('Alcester Town Hall bookings'),
        actions: [IconButton(onPressed: loading ? null : () => refresh(),
          icon: const Icon(Icons.refresh), tooltip: 'Refresh bookings')]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        const Text('27–28 February 2027 · Europe/London'),
        if (loading) const LinearProgressIndicator(),
        if (error != null) Text(error!),
        if (!loading && report == null && error == null)
          const Text('The Alcester investigation has no published booking record.'),
        if (report != null) ...[
          Text('${report!['reserved']} reserved · ${report!['remaining'] ?? '—'} available'),
          TextField(controller: capacity, enabled: !loading,
            decoration: const InputDecoration(labelText: 'Maximum ticket capacity'),
            keyboardType: TextInputType.number),
          SwitchListTile(title: const Text('Enable bookings'), value: enabled,
            onChanged: loading ? null : (value) => setState(() => enabled = value)),
          SwitchListTile(title: const Text('Allow instalments'), value: instalments,
            onChanged: loading ? null : (value) => setState(() => instalments = value)),
          if (instalments) TextField(controller: minimum, enabled: !loading,
            decoration: const InputDecoration(labelText: 'Minimum instalment in pence'),
            keyboardType: TextInputType.number),
          FilledButton(onPressed: loading ? null : () => refresh(save: true),
            child: const Text('Save booking settings')),
          for (final booking in bookings)
            ExpansionTile(title: Text(booking['customer'].toString()),
              subtitle: Text('${booking['email']} · ${booking['places']} places · ${booking['status']}'
                '\n${money(booking['paid_pence'])} paid · ${money(booking['outstanding_pence'])} outstanding'
                '${booking['overdue'] == true ? ' · Overdue' : ''}'),
              children: [
                ListTile(title: Text('Reference ${booking['reference']}')),
                for (final payment in booking['payments'] as List)
                  ListTile(title: Text('${payment['kind']} · ${money(payment['amount_pence'])}'),
                    subtitle: Text(payment['status'].toString())),
              ]),
        ],
      ]),
    );
  }
}
