import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../services/companion_service.dart';
import '../../state/auth_provider.dart';

class WorkflowsScreen extends StatefulWidget {
  const WorkflowsScreen({super.key});

  @override
  State<WorkflowsScreen> createState() => _WorkflowsScreenState();
}

class _WorkflowsScreenState extends State<WorkflowsScreen> {
  final CompanionService _service = CompanionService();
  List<dynamic> _workflows = [];
  bool _loading = true;
  String? _runningName;

  @override
  void initState() {
    super.initState();
    _loadWorkflows();
  }

  Future<void> _loadWorkflows() async {
    setState(() => _loading = true);
    try {
      final uid = context.read<AuthProvider>().userId;
      final list = await _service.getWorkflows(userId: uid);
      if (mounted) {
        setState(() {
          _workflows = list;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _run(String name) async {
    setState(() => _runningName = name);
    try {
      final uid = context.read<AuthProvider>().userId;
      final res = await _service.runWorkflow(name, userId: uid);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(res['message']?.toString() ?? 'Workflow "$name" executed!')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: MitraConstants.errorRed),
        );
      }
    } finally {
      if (mounted) setState(() => _runningName = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: MitraConstants.bgDark,
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: MitraConstants.accentCyan))
          : RefreshIndicator(
              onRefresh: _loadWorkflows,
              child: _workflows.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Text('No workflows available.', style: TextStyle(color: MitraConstants.textMuted)),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _workflows.length,
                      itemBuilder: (context, index) {
                        final wf = _workflows[index];
                        final name = (wf is Map ? (wf['name'] ?? wf['id'] ?? 'Workflow') : wf).toString();
                        final desc = wf is Map ? (wf['description'] ?? '').toString() : '';
                        final isRunning = _runningName == name;

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: MitraConstants.cardDark,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: MitraConstants.borderDark),
                          ),
                          child: ListTile(
                            leading: const Icon(Icons.play_circle_outline, color: MitraConstants.accentCyan),
                            title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                            subtitle: desc.isNotEmpty
                                ? Text(desc, style: const TextStyle(color: MitraConstants.textMuted, fontSize: 12))
                                : null,
                            trailing: ElevatedButton(
                              onPressed: isRunning ? null : () => _run(name),
                              style: ElevatedButton.styleFrom(backgroundColor: MitraConstants.primaryIndigo),
                              child: isRunning
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Run', style: TextStyle(color: Colors.white)),
                            ),
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
