import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../services/companion_service.dart';
import '../../state/auth_provider.dart';

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key});

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  final CompanionService _service = CompanionService();
  List<dynamic> _tasks = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadTasks();
  }

  Future<void> _loadTasks() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final uid = context.read<AuthProvider>().userId;
      final tasks = await _service.getTasks(userId: uid);
      if (mounted) {
        setState(() {
          _tasks = tasks;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _showCreateTaskDialog() async {
    final titleCtrl = TextEditingController();
    String priority = 'medium';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: MitraConstants.cardDark,
          title: const Text('New Task', style: TextStyle(color: Colors.white)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: const InputDecoration(
                  hintText: 'Task title...',
                  hintStyle: TextStyle(color: MitraConstants.textMuted),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: priority,
                dropdownColor: MitraConstants.cardDark,
                style: const TextStyle(color: Colors.white),
                items: const [
                  DropdownMenuItem(value: 'low', child: Text('Low Priority')),
                  DropdownMenuItem(value: 'medium', child: Text('Medium Priority')),
                  DropdownMenuItem(value: 'high', child: Text('High Priority')),
                ],
                onChanged: (v) => setDialogState(() => priority = v ?? 'medium'),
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
                await _service.createTask(title, priority: priority, userId: uid);
                _loadTasks();
              },
              child: const Text('Create', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MitraConstants.bgDark,
      floatingActionButton: FloatingActionButton(
        backgroundColor: MitraConstants.primaryIndigo,
        onPressed: _showCreateTaskDialog,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: MitraConstants.accentCyan))
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!, style: const TextStyle(color: MitraConstants.errorRed)),
                      const SizedBox(height: 8),
                      ElevatedButton(onPressed: _loadTasks, child: const Text('Retry')),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadTasks,
                  child: _tasks.isEmpty
                      ? ListView(
                          children: const [
                            SizedBox(height: 120),
                            Center(
                              child: Text(
                                'No tasks yet. Tap + or ask MITRA to add a task!',
                                style: TextStyle(color: MitraConstants.textMuted),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.all(16),
                          itemCount: _tasks.length,
                          itemBuilder: (context, index) {
                            final task = _tasks[index] as Map<String, dynamic>;
                            final id = (task['id'] ?? task['task_id'] ?? '').toString();
                            final title = (task['title'] ?? 'Untitled Task').toString();
                            final status = (task['status'] ?? 'pending').toString();
                            final priority = (task['priority'] ?? 'medium').toString();
                            final isDone = status == 'completed' || status == 'done';

                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              decoration: BoxDecoration(
                                color: MitraConstants.cardDark,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: MitraConstants.borderDark),
                              ),
                              child: ListTile(
                                leading: Checkbox(
                                  value: isDone,
                                  activeColor: MitraConstants.accentGreen,
                                  onChanged: (val) async {
                                    final uid = context.read<AuthProvider>().userId;
                                    await _service.updateTaskStatus(
                                      id,
                                      val == true ? 'completed' : 'pending',
                                      userId: uid,
                                    );
                                    _loadTasks();
                                  },
                                ),
                                title: Text(
                                  title,
                                  style: TextStyle(
                                    color: isDone ? MitraConstants.textMuted : Colors.white,
                                    decoration: isDone ? TextDecoration.lineThrough : null,
                                  ),
                                ),
                                subtitle: Text(
                                  'Priority: ${priority.toUpperCase()}',
                                  style: const TextStyle(color: MitraConstants.textMuted, fontSize: 11),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete_outline, color: MitraConstants.textMuted, size: 20),
                                  onPressed: () async {
                                    final uid = context.read<AuthProvider>().userId;
                                    await _service.deleteTask(id, userId: uid);
                                    _loadTasks();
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
