import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../state/auth_provider.dart';
import '../../state/chat_provider.dart';
import 'chat_bubble.dart';
import 'thinking_dots.dart';

/// Draggable Floating MITRA Companion Orb & Floating Chat Window
/// Matches the website's <mitra-companion> (MITRAButton + MITRAWindow + Header + CapabilityLauncher + Footer).
class MitraFloatingOrb extends StatefulWidget {
  const MitraFloatingOrb({super.key});

  @override
  State<MitraFloatingOrb> createState() => _MitraFloatingOrbState();
}

class _MitraFloatingOrbState extends State<MitraFloatingOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ringController;

  bool _isExpanded = false;
  double? _right;
  double? _bottom;

  @override
  void initState() {
    super.initState();
    _ringController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _ringController.dispose();
    super.dispose();
  }

  void _toggleWindow() {
    final uid = context.read<AuthProvider>().userId;
    context.read<ChatProvider>().addWelcomeMessage(userId: uid);
    setState(() => _isExpanded = !_isExpanded);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final rightPos = (_right ?? 18).clamp(8.0, size.width - 76);
    final bottomPos = (_bottom ?? 84).clamp(16.0, size.height - 200);

    if (_isExpanded) {
      return Positioned(
        left: 12,
        right: 12,
        bottom: bottomInset > 0 ? bottomInset + 8 : 74,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.92, end: 1.0),
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          builder: (context, scale, child) {
            return Transform.scale(
              scale: scale,
              alignment: Alignment.bottomRight,
              child: Opacity(opacity: ((scale - 0.92) / 0.08).clamp(0.0, 1.0), child: child),
            );
          },
          child: _FloatingMitraWindow(
            onMinimize: () => setState(() => _isExpanded = false),
          ),
        ),
      );
    }

    return Positioned(
      right: rightPos,
      bottom: bottomPos,
      child: GestureDetector(
        onPanUpdate: (details) {
          setState(() {
            _right = (rightPos - details.delta.dx).clamp(8.0, size.width - 76);
            _bottom = (bottomPos - details.delta.dy).clamp(16.0, size.height - 200);
          });
        },
        onTap: _toggleWindow,
        child: SizedBox(
          width: 74,
          height: 74,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Pulsing outer ring (.mitra-fab::before)
              AnimatedBuilder(
                animation: _ringController,
                builder: (context, child) {
                  final scale = 0.9 + (_ringController.value * 0.35);
                  final opacity = (1.0 - _ringController.value) * 0.75;
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFF6B4CFF).withValues(alpha: opacity),
                          width: 2,
                        ),
                      ),
                    ),
                  );
                },
              ),
              // Main 64x64 Orb (.mitra-fab) with Official MITRA Avatar
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF6B4CFF), Color(0xFF4A3AFF)],
                  ),
                  border: Border.all(
                    color: const Color(0xFFA29BFE).withValues(alpha: 0.7),
                    width: 2,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF6B4CFF).withValues(alpha: 0.55),
                      blurRadius: 20,
                      spreadRadius: 1,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: Image.asset(
                    context.watch<ChatProvider>().activeAvatarPath,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              // Green Online Indicator (.mitra-online-indicator)
              Positioned(
                bottom: 7,
                right: 7,
                child: Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: const Color(0xFF00E676),
                    shape: BoxShape.circle,
                    border: Border.all(color: const Color(0xFF222222), width: 2),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FloatingMitraWindow extends StatefulWidget {
  final VoidCallback onMinimize;

  const _FloatingMitraWindow({required this.onMinimize});

  @override
  State<_FloatingMitraWindow> createState() => _FloatingMitraWindowState();
}

class _FloatingMitraWindowState extends State<_FloatingMitraWindow> {
  final ScrollController _scrollController = ScrollController();
  final TextEditingController _inputController = TextEditingController();
  bool _launcherOpen = false;

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send(String text, {bool speak = false}) {
    final clean = text.trim();
    if (clean.isEmpty) return;
    final uid = context.read<AuthProvider>().userId;
    context.read<ChatProvider>().sendUserPrompt(clean, userId: uid, speakResponse: speak);
    _inputController.clear();
    _scrollToBottom();
  }

  void _openAvatarPicker() {
    showDialog(
      context: context,
      builder: (ctx) {
        final chat = ctx.watch<ChatProvider>();
        return AlertDialog(
          backgroundColor: const Color(0xFF18181F),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
          ),
          title: const Text(
            'Custom Companion System',
            style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: 300,
            child: GridView.count(
              shrinkWrap: true,
              crossAxisCount: 2,
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              children: ChatProvider.avatarPresets.map((preset) {
                final selected = chat.activeAvatarPath == preset.assetPath;
                return InkWell(
                  onTap: () {
                    chat.setAvatar(preset.assetPath);
                    Navigator.pop(ctx);
                  },
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: selected ? const Color(0xFF6B4CFF).withValues(alpha: 0.2) : const Color(0xFF1F1F28),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: selected ? const Color(0xFFA29BFE) : Colors.white.withValues(alpha: 0.08),
                        width: selected ? 1.8 : 1,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 54,
                          height: 54,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected ? const Color(0xFF00E676) : Colors.white24,
                              width: 1.5,
                            ),
                          ),
                          child: ClipOval(
                            child: Image.asset(preset.assetPath, fit: BoxFit.cover),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          preset.name,
                          style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                chat.setAvatar(ChatProvider.avatarPresets.first.assetPath);
                Navigator.pop(ctx);
              },
              child: const Text('Reset to Robot', style: TextStyle(color: Color(0xFFA29BFE))),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Close', style: TextStyle(color: Colors.white70)),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.watch<ChatProvider>();
    final auth = context.read<AuthProvider>();
    final maxHeight = MediaQuery.of(context).size.height * 0.72;

    return Material(
      color: Colors.transparent,
      child: Container(
        height: maxHeight,
        decoration: BoxDecoration(
          color: const Color(0xEB141418),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12), width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
              blurRadius: 32,
              offset: const Offset(0, 8),
            ),
            BoxShadow(
              color: const Color(0xFF6B4CFF).withValues(alpha: 0.22),
              blurRadius: 24,
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Stack(
            children: [
              Column(
                children: [
                  // Header (.mitra-header)
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1A1A22),
                      border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF00E676),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: _openAvatarPicker,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFFA29BFE).withValues(alpha: 0.7),
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF6C5CE7).withValues(alpha: 0.5),
                                  blurRadius: 8,
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Image.asset(chatProvider.activeAvatarPath, fit: BoxFit.cover),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'MITRA',
                                style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              Text(
                                'Ready',
                                style: TextStyle(color: Color(0xFF00E676), fontSize: 9.5, fontWeight: FontWeight.w500),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: Icon(Icons.face_retouching_natural, color: Colors.white.withValues(alpha: 0.7), size: 18),
                          tooltip: 'Change Avatar',
                          onPressed: _openAvatarPicker,
                        ),
                        IconButton(
                          icon: Icon(Icons.refresh, color: Colors.white.withValues(alpha: 0.65), size: 18),
                          tooltip: 'New Chat',
                          onPressed: () => chatProvider.clearConversation(userId: auth.userId),
                        ),
                        IconButton(
                          icon: Icon(Icons.remove, color: Colors.white.withValues(alpha: 0.8), size: 22),
                          tooltip: 'Minimize Chatbot',
                          onPressed: widget.onMinimize,
                        ),
                      ],
                    ),
                  ),

                  // Conversation Panel
                  Expanded(
                    child: Builder(
                      builder: (context) {
                        final showThinking = chatProvider.isLoading &&
                            (chatProvider.messages.isEmpty || !chatProvider.messages.last.isStreaming);
                        if (chatProvider.messages.isNotEmpty && chatProvider.messages.last.isStreaming) {
                          _scrollToBottom();
                        }
                        return ListView.builder(
                          controller: _scrollController,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          itemCount: chatProvider.messages.length + (showThinking ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == chatProvider.messages.length) {
                              return const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 14,
                                      backgroundColor: Color(0xFF6B4CFF),
                                      child: Icon(Icons.auto_awesome, size: 14, color: Colors.white),
                                    ),
                                    SizedBox(width: 10),
                                    ThinkingDots(),
                                  ],
                                ),
                              );
                            }

                            final msg = chatProvider.messages[index];
                            return ChatBubble(
                              message: msg,
                              onSpeak: () => chatProvider.voiceService.speak(msg.content),
                              onActionResponse: (actionId, approved) {
                                chatProvider.handleActionConfirmation(actionId, approved);
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),

                  // Footer (.mitra-footer-container)
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF15151D),
                      border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 6),
                          child: Row(
                            children: [
                              IconButton(
                                icon: Icon(
                                  Icons.apps,
                                  color: _launcherOpen ? const Color(0xFFA29BFE) : Colors.white.withValues(alpha: 0.7),
                                  size: 20,
                                ),
                                tooltip: 'Capabilities',
                                onPressed: () => setState(() => _launcherOpen = !_launcherOpen),
                              ),
                              IconButton(
                                icon: Icon(
                                  chatProvider.voiceService.isListening ? Icons.mic : Icons.mic_none,
                                  color: chatProvider.voiceService.isListening
                                      ? Colors.redAccent
                                      : Colors.white.withValues(alpha: 0.7),
                                  size: 20,
                                ),
                                tooltip: 'Voice Input',
                                onPressed: () {
                                  if (chatProvider.voiceService.isListening) {
                                    chatProvider.voiceService.stopListening();
                                  } else {
                                    chatProvider.voiceService.startListening(
                                      onResult: (words) {
                                        if (words.isNotEmpty) {
                                          _send(words, speak: true);
                                        }
                                      },
                                    );
                                  }
                                },
                              ),
                              Expanded(
                                child: TextField(
                                  controller: _inputController,
                                  style: const TextStyle(color: Colors.white, fontSize: 13.5),
                                  decoration: InputDecoration(
                                    hintText: 'Message MITRA...',
                                    hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.45), fontSize: 13),
                                    filled: true,
                                    fillColor: Colors.white.withValues(alpha: 0.06),
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(18),
                                      borderSide: BorderSide.none,
                                    ),
                                  ),
                                  onSubmitted: _send,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [Color(0xFF6B4CFF), Color(0xFF4A3AFF)],
                                  ),
                                ),
                                child: IconButton(
                                  icon: const Icon(Icons.send, color: Colors.white, size: 17),
                                  onPressed: () => _send(_inputController.text),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('MITRA AI', style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.4))),
                              Text(' · ', style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.4))),
                              const Text('Terms', style: TextStyle(fontSize: 10, color: Color(0xFFA29BFE))),
                              Text(' · ', style: TextStyle(fontSize: 10, color: Colors.white.withValues(alpha: 0.4))),
                              const Text('Privacy', style: TextStyle(fontSize: 10, color: Color(0xFFA29BFE))),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              // Tools & Capabilities Grid Overlay (CapabilityLauncher.js)
              if (_launcherOpen)
                Positioned.fill(
                  child: Container(
                    color: const Color(0xF514141A),
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Tools & Capabilities',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close, color: Colors.white70),
                              onPressed: () => setState(() => _launcherOpen = false),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Expanded(
                          child: GridView.count(
                            crossAxisCount: 3,
                            crossAxisSpacing: 10,
                            mainAxisSpacing: 10,
                            children: [
                              _capTile('Calendar', Icons.calendar_today, () => _pickCap('Show my schedule today')),
                              _capTile('Reminders', Icons.notifications, () => _pickCap('Set a reminder')),
                              _capTile('Tasks', Icons.check_box, () => _pickCap('Show my pending tasks')),
                              _capTile('Email', Icons.email, () => _pickCap('Check or send an email')),
                              _capTile('WhatsApp', Icons.chat, () => _pickCap('Send a WhatsApp message')),
                              _capTile('Summarize', Icons.subject, () => _pickCap('Summarize my day')),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _pickCap(String prompt) {
    setState(() => _launcherOpen = false);
    _send(prompt);
  }

  Widget _capTile(String title, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF1F1F28),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: const Color(0xFFA29BFE), size: 22),
            const SizedBox(height: 6),
            Text(title, style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}
