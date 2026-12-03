import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../services/companion_service.dart';
import '../../state/auth_provider.dart';

class RemindersScreen extends StatefulWidget {
  const RemindersScreen({super.key});

  @override
  State<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends State<RemindersScreen> {
  final CompanionService _service = CompanionService();
  List<dynamic> _reminders = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadReminders();
  }

  Future<void> _loadReminders() async {
    setState(() => _loading = true);
    try {
      final uid = context.read<AuthProvider>().userId;
      final list = await _service.getReminders(userId: uid);
      if (mounted) {
        setState(() {
          _reminders = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showCreateReminderDialog() async {
    final msgCtrl = TextEditingController();
    final timeCtrl = TextEditingController(text: '18:00');

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MitraConstants.cardDark,
        title: const Text('New Reminder', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: msgCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Remind me to...',
                hintStyle: TextStyle(color: MitraConstants.textMuted),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: timeCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Time (e.g. 18:00 or Tomorrow 9 AM)',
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
              final msg = msgCtrl.text.trim();
              if (msg.isEmpty) return;
              Navigator.pop(ctx);
              final uid = context.read<AuthProvider>().userId;
              await _service.createReminder(msg, timeCtrl.text.trim(), userId: uid);
              _loadReminders();
            },
            child: const Text('Save', style: TextStyle(color: Colors.white)),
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
        onPressed: _showCreateReminderDialog,
        child: const Icon(Icons.alarm_add, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: MitraConstants.accentCyan))
          : RefreshIndicator(
              onRefresh: _loadReminders,
              child: _reminders.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Text(
                            'No active reminders. Tap + to create one!',
                            style: TextStyle(color: MitraConstants.textMuted),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _reminders.length,
                      itemBuilder: (context, index) {
                        final rem = _reminders[index] as Map<String, dynamic>;
                        final id = (rem['id'] ?? rem['reminder_id'] ?? '').toString();
                        final message = (rem['message'] ?? rem['title'] ?? 'Reminder').toString();
                        final time = (rem['time'] ?? rem['remind_at'] ?? '').toString();

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: MitraConstants.cardDark,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: MitraConstants.borderDark),
                          ),
                          child: ListTile(
                            leading: const Icon(Icons.notifications_active, color: MitraConstants.warningAmber),
                            title: Text(message, style: const TextStyle(color: Colors.white)),
                            subtitle: Text(time, style: const TextStyle(color: MitraConstants.textMuted, fontSize: 12)),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, color: MitraConstants.textMuted, size: 20),
                              onPressed: () async {
                                final uid = context.read<AuthProvider>().userId;
                                await _service.deleteReminder(id, userId: uid);
                                _loadReminders();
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
