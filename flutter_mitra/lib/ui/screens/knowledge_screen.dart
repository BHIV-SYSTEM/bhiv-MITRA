import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../services/companion_service.dart';
import '../../state/auth_provider.dart';

class KnowledgeScreen extends StatefulWidget {
  const KnowledgeScreen({super.key});

  @override
  State<KnowledgeScreen> createState() => _KnowledgeScreenState();
}

class _KnowledgeScreenState extends State<KnowledgeScreen> {
  final CompanionService _service = CompanionService();
  Map<String, dynamic> _facts = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadMemory();
  }

  Future<void> _loadMemory() async {
    setState(() => _loading = true);
    try {
      final uid = context.read<AuthProvider>().userId;
      final facts = await _service.getMemory(userId: uid);
      if (mounted) {
        setState(() {
          _facts = facts;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showAddFactDialog() async {
    final keyCtrl = TextEditingController();
    final valCtrl = TextEditingController();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: MitraConstants.cardDark,
        title: const Text('Add Memory Fact', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: keyCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Key (e.g. favorite_language)',
                hintStyle: TextStyle(color: MitraConstants.textMuted),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: valCtrl,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Value (e.g. Hindi & English)',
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
              final k = keyCtrl.text.trim();
              final v = valCtrl.text.trim();
              if (k.isEmpty || v.isEmpty) return;
              Navigator.pop(ctx);
              final uid = context.read<AuthProvider>().userId;
              await _service.setMemoryFact(k, v, userId: uid);
              _loadMemory();
            },
            child: const Text('Save', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entries = _facts.entries.toList();
    return Scaffold(
      backgroundColor: MitraConstants.bgDark,
      floatingActionButton: FloatingActionButton(
        backgroundColor: MitraConstants.primaryIndigo,
        onPressed: _showAddFactDialog,
        child: const Icon(Icons.add, color: Colors.white),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: MitraConstants.accentCyan))
          : RefreshIndicator(
              onRefresh: _loadMemory,
              child: entries.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Text(
                            'No stored knowledge facts yet. Tap + to teach MITRA!',
                            style: TextStyle(color: MitraConstants.textMuted),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: entries.length,
                      itemBuilder: (context, index) {
                        final entry = entries[index];
                        final valStr = entry.value is Map
                            ? (entry.value['value'] ?? entry.value).toString()
                            : entry.value.toString();

                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: MitraConstants.cardDark,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: MitraConstants.borderDark),
                          ),
                          child: ListTile(
                            leading: const Icon(Icons.psychology, color: MitraConstants.primaryPurpleGlow),
                            title: Text(entry.key, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                            subtitle: Text(valStr, style: const TextStyle(color: MitraConstants.textSecondary)),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, color: MitraConstants.textMuted, size: 20),
                              onPressed: () async {
                                final uid = context.read<AuthProvider>().userId;
                                await _service.deleteMemoryFact(entry.key, userId: uid);
                                _loadMemory();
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
