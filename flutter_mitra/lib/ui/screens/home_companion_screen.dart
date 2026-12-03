import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../state/chat_provider.dart';
import '../../state/auth_provider.dart';
import '../widgets/chat_bubble.dart';
import '../widgets/chat_input_bar.dart';
import '../widgets/thinking_dots.dart';

class HomeCompanionScreen extends StatefulWidget {
  final Function(int tabIndex)? onNavigateTab;

  const HomeCompanionScreen({super.key, this.onNavigateTab});

  @override
  State<HomeCompanionScreen> createState() => _HomeCompanionScreenState();
}

class _HomeCompanionScreenState extends State<HomeCompanionScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _guestBannerDismissed = false;

  @override
  void initState() {
    super.initState();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _send(String text, {bool speak = false}) {
    final uid = context.read<AuthProvider>().userId;
    context.read<ChatProvider>().sendUserPrompt(text, userId: uid, speakResponse: speak);
    _scrollToBottom();
  }

  String _getGreetingTime() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Good morning';
    if (hour >= 12 && hour < 17) return 'Good afternoon';
    if (hour >= 17 && hour < 22) return 'Good evening';
    return 'Good night';
  }

  @override
  Widget build(BuildContext context) {
    final chatProvider = context.watch<ChatProvider>();
    final auth = context.watch<AuthProvider>();

    final hasUserMessages = chatProvider.messages.any((m) => m.isUser) || chatProvider.messages.length > 1;
    final showThinking = chatProvider.isLoading &&
        (chatProvider.messages.isEmpty || !chatProvider.messages.last.isStreaming);

    if (chatProvider.messages.isNotEmpty && chatProvider.messages.last.isStreaming) {
      _scrollToBottom();
    }

    return Column(
      children: [
        Expanded(
          child: !hasUserMessages
              ? _buildCompanionHomeView(context, auth)
              : ListView.builder(
                  controller: _scrollController,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  itemCount: chatProvider.messages.length + (showThinking ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (index == chatProvider.messages.length) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 15,
                              backgroundColor: MitraConstants.primaryIndigo,
                              child: Icon(Icons.bolt, size: 15, color: Colors.white),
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
                ),
        ),
        ChatInputBar(
          isListening: chatProvider.voiceService.isListening,
          onSendMessage: (text) => _send(text),
          onStartVoice: () {
            chatProvider.voiceService.startListening(
              onResult: (words) {
                if (words.isNotEmpty) {
                  _send(words, speak: true);
                }
              },
            );
          },
          onStopVoice: () => chatProvider.voiceService.stopListening(),
        ),
      ],
    );
  }

  Widget _buildCompanionHomeView(BuildContext context, AuthProvider auth) {
    final dateStr = DateFormat('EEEE, MMM d').format(DateTime.now());
    final firstName = auth.isGuest ? 'Guest User' : auth.userName.split(' ').first;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Hero Header Card (matches ConversationCenter.tsx)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: MitraConstants.cardDark,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: MitraConstants.borderDark),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: MitraConstants.primaryIndigo.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: MitraConstants.primaryIndigo.withValues(alpha: 0.35)),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Image.asset(
                      context.watch<ChatProvider>().activeAvatarPath,
                      fit: BoxFit.cover,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Text(
                            'PERSONAL AI COMPANION',
                            style: TextStyle(
                              color: MitraConstants.primaryPurpleGlow,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.9,
                            ),
                          ),
                          SizedBox(width: 6),
                          CircleAvatar(radius: 3, backgroundColor: MitraConstants.accentGreen),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${_getGreetingTime()}, $firstName',
                        style: const TextStyle(
                          color: MitraConstants.textPrimary,
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dateStr,
                        style: const TextStyle(color: MitraConstants.textMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // 2. Guest Session Banner (matches ConversationCenter.tsx)
          if (auth.isGuest && !_guestBannerDismissed) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: MitraConstants.warningAmber.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: MitraConstants.warningAmber.withOpacity(0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: MitraConstants.warningAmber.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.person_add_alt_1, color: MitraConstants.warningAmber, size: 16),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Save Your Companion Workspace',
                          style: TextStyle(color: Color(0xFFFDE68A), fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'You are in a guest session. Create an account to preserve conversations, schedule, and connected accounts.',
                    style: TextStyle(color: Color(0xCCFCD34D), fontSize: 11.5, height: 1.4),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => setState(() => _guestBannerDismissed = true),
                        child: const Text('Continue as guest', style: TextStyle(color: MitraConstants.textMuted, fontSize: 12)),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed: () => Navigator.of(context).pushReplacementNamed('/login'),
                        icon: const Icon(Icons.arrow_forward, size: 14),
                        label: const Text('Create account', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: MitraConstants.warningAmber,
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // 3. Primary Prompt Heading
          const SizedBox(height: 20),
          const Text(
            'How can I help you today?',
            style: TextStyle(color: MitraConstants.textPrimary, fontSize: 19, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 4),
          const Text(
            'Ask questions, plan your daily agenda, manage tasks, or run automated workflows.',
            style: TextStyle(color: MitraConstants.textMuted, fontSize: 13, height: 1.4),
          ),

          // 4. Suggested Actions (exact 5 cards from ConversationCenter.tsx)
          const SizedBox(height: 18),
          const Text(
            'SUGGESTED ACTIONS',
            style: TextStyle(
              color: MitraConstants.textMuted,
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 10),
          _suggestedActionCard(
            icon: Icons.bolt,
            color: MitraConstants.warningAmber,
            title: 'Morning Briefing',
            subtitle: 'Summary of schedule & tasks',
            onTap: () => _send('Run my morning briefing'),
          ),
          _suggestedActionCard(
            icon: Icons.explore,
            color: MitraConstants.primaryPurpleGlow,
            title: 'Plan My Day',
            subtitle: 'Prioritize tasks & routines',
            onTap: () => _send('Plan my day'),
          ),
          _suggestedActionCard(
            icon: Icons.calendar_today,
            color: MitraConstants.accentCyan,
            title: 'Calendar Schedule',
            subtitle: 'Upcoming events & meetings',
            onTap: () => widget.onNavigateTab?.call(2),
          ),
          _suggestedActionCard(
            icon: Icons.check_box_outlined,
            color: MitraConstants.accentGreen,
            title: 'Tasks & To-Dos',
            subtitle: 'Open pending priority board',
            onTap: () => widget.onNavigateTab?.call(3),
          ),
          _suggestedActionCard(
            icon: Icons.notifications_none,
            color: const Color(0xFFC084FC),
            title: 'Create Reminder',
            subtitle: 'Set timed companion alert',
            onTap: () => _send('Create a reminder'),
          ),
        ],
      ),
    );
  }

  Widget _suggestedActionCard({
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: MitraConstants.cardDark,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: MitraConstants.borderDark),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: color.withOpacity(0.25)),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(color: MitraConstants.textPrimary, fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(color: MitraConstants.textMuted, fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: MitraConstants.textMuted, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
