import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../services/companion_service.dart';
import '../../state/auth_provider.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final CompanionService _service = CompanionService();
  List<dynamic> _events = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    setState(() => _loading = true);
    try {
      final uid = context.read<AuthProvider>().userId;
      final events = await _service.getCalendarEvents(userId: uid);
      if (mounted) {
        setState(() {
          _events = events;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showCreateEventDialog() async {
    final titleCtrl = TextEditingController();
    final locationCtrl = TextEditingController();
    DateTime selectedDate = DateTime.now().add(const Duration(hours: 1));

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MitraConstants.cardDark,
        title: const Text('New Calendar Event', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Event title...',
                hintStyle: TextStyle(color: MitraConstants.textMuted),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: locationCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Location (optional)...',
                hintStyle: TextStyle(color: MitraConstants.textMuted),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: MitraConstants.primaryIndigo),
            onPressed: () async {
              final title = titleCtrl.text.trim();
              if (title.isEmpty) return;
              Navigator.pop(ctx);
              final uid = context.read<AuthProvider>().userId;
              await _service.createCalendarEvent(
                title: title,
                start: selectedDate.toIso8601String(),
                end: selectedDate.add(const Duration(hours: 1)).toIso8601String(),
                location: locationCtrl.text.trim(),
                userId: uid,
              );
              _loadEvents();
            },
            child: const Text('Add Event', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MitraConstants.bgDark,
      floatingActionButton: FloatingActionButton(
        backgroundColor: MitraConstants.primaryIndigo,
        onPressed: _showCreateEventDialog,
        child: const Icon(Icons.event, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: MitraConstants.accentCyan))
          : RefreshIndicator(
              onRefresh: _loadEvents,
              child: _events.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Text(
                            'No calendar events yet. Tap + or ask MITRA to schedule one!',
                            style: TextStyle(color: MitraConstants.textMuted),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _events.length,
                      itemBuilder: (context, index) {
                        final ev = _events[index] as Map<String, dynamic>;
                        final id = (ev['id'] ?? ev['event_id'] ?? '').toString();
                        final title = (ev['title'] ?? 'Event').toString();
                        final start = (ev['start'] ?? ev['start_time'] ?? '').toString();
                        final location = (ev['location'] ?? '').toString();

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: MitraConstants.cardDark,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: MitraConstants.borderDark),
                          ),
                          child: ListTile(
                            leading: const Icon(Icons.calendar_today, color: MitraConstants.accentCyan),
                            title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                            subtitle: Text(
                              location.isNotEmpty ? '$start • $location' : start,
                              style: const TextStyle(color: MitraConstants.textMuted, fontSize: 12),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, color: MitraConstants.textMuted, size: 20),
                              onPressed: () async {
                                final uid = context.read<AuthProvider>().userId;
                                await _service.deleteCalendarEvent(id, userId: uid);
                                _loadEvents();
                              },
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
