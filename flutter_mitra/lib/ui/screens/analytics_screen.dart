import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../services/companion_service.dart';
import '../../state/auth_provider.dart';

class AnalyticsScreen extends StatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  State<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends State<AnalyticsScreen> {
  final CompanionService _service = CompanionService();
  Map<String, dynamic> _analytics = {};
  List<dynamic> _habits = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final uid = context.read<AuthProvider>().userId;
      final results = await Future.wait([
        _service.getAnalytics(userId: uid),
        _service.getHabits(userId: uid),
      ]);
      if (mounted) {
        setState(() {
          _analytics = results[0] as Map<String, dynamic>;
          _habits = results[1] as List<dynamic>;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showCreateHabitDialog() async {
    final nameCtrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MitraConstants.cardDark,
        title: const Text('New Daily Habit', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: nameCtrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Habit name (e.g. Morning Walk)',
            hintStyle: TextStyle(color: MitraConstants.textMuted),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: MitraConstants.primaryIndigo),
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              Navigator.pop(ctx);
              final uid = context.read<AuthProvider>().userId;
              await _service.createHabit(name, userId: uid);
              _loadAll();
            },
            child: const Text('Add', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final score = _analytics['productivity_score'] ?? 0;
    final completionRate = _analytics['completion_rate'] ?? 0;
    final focusWindow = _analytics['peak_focus_window'] ?? '9:00 AM – 11:30 AM';

    return Scaffold(
      backgroundColor: MitraConstants.bgDark,
      floatingActionButton: FloatingActionButton(
        backgroundColor: MitraConstants.primaryIndigo,
        onPressed: _showCreateHabitDialog,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: MitraConstants.accentCyan))
          : RefreshIndicator(
              onRefresh: _loadAll,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Row(
                    children: [
                      Expanded(child: _kpiCard('Productivity', '$score%', Icons.trending_up, MitraConstants.accentCyan)),
                      const SizedBox(width: 12),
                      Expanded(child: _kpiCard('Completion', '$completionRate%', Icons.check_circle_outline, MitraConstants.accentGreen)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _kpiCard('Peak Focus Window', '$focusWindow', Icons.bolt, MitraConstants.primaryPurpleGlow),
                  const SizedBox(height: 24),
                  const Text(
                    'Daily Habits',
                    style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  if (_habits.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text('No habits tracked yet. Tap + to add one!', style: TextStyle(color: MitraConstants.textMuted)),
                      ),
                    )
                  else
                    ..._habits.map((h) {
                      final habit = h as Map<String, dynamic>;
                      final id = (habit['id'] ?? habit['habit_id'] ?? '').toString();
                      final name = (habit['name'] ?? 'Habit').toString();
                      final done = habit['completed_today'] == true || habit['completed'] == true;
                      final streak = habit['streak'] ?? 0;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: MitraConstants.cardDark,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: MitraConstants.borderDark),
                        ),
                        child: ListTile(
                          leading: Checkbox(
                            value: done,
                            activeColor: MitraConstants.accentGreen,
                            onChanged: (_) async {
                              final uid = context.read<AuthProvider>().userId;
                              await _service.toggleHabit(id, userId: uid);
                              _loadAll();
                            },
                          ),
                          title: Text(name, style: const TextStyle(color: Colors.white)),
                          subtitle: Text('Streak: $streak days', style: const TextStyle(color: MitraConstants.textMuted, fontSize: 12)),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: MitraConstants.textMuted, size: 20),
                            onPressed: () async {
                              final uid = context.read<AuthProvider>().userId;
                              await _service.deleteHabit(id, userId: uid);
                              _loadAll();
                            },
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }

  Widget _kpiCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: MitraConstants.cardDark,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: MitraConstants.borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 18),
              const SizedBox(width: 6),
              Text(title, style: const TextStyle(color: MitraConstants.textSecondary, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
