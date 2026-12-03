import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants.dart';
import '../../models/chat_message.dart';
import '../../state/chat_provider.dart';
import 'action_confirmation_card.dart';

class ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final VoidCallback? onSpeak;
  final Function(String actionId, bool approved)? onActionResponse;

  const ChatBubble({
    super.key,
    required this.message,
    this.onSpeak,
    this.onActionResponse,
  });

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (context, anim, child) {
        return Opacity(
          opacity: anim,
          child: Transform.translate(
            offset: Offset(0, 8 * (1 - anim)),
            child: child,
          ),
        );
      },
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 16.0),
      child: Column(
        crossAxisAlignment: isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!isUser) ...[
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: MitraConstants.primaryPurpleGlow.withValues(alpha: 0.6), width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: MitraConstants.primaryIndigo.withValues(alpha: 0.3),
                        blurRadius: 8,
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
                const SizedBox(width: 10),
              ],
              Flexible(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isUser
                        ? MitraConstants.primaryIndigo.withOpacity(0.9)
                        : MitraConstants.cardDark,
                    border: Border.all(
                      color: isUser
                          ? MitraConstants.primaryIndigo
                          : MitraConstants.borderDark,
                      width: 1,
                    ),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(16),
                      topRight: const Radius.circular(16),
                      bottomLeft: isUser ? const Radius.circular(16) : Radius.zero,
                      bottomRight: isUser ? Radius.zero : const Radius.circular(16),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.2),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                        message.content,
                        style: TextStyle(
                          color: isUser ? Colors.white : MitraConstants.textLight,
                          fontSize: 15,
                          height: 1.4,
                        ),
                      ),
                      if (!isUser && onSpeak != null) ...[
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: InkWell(
                            onTap: onSpeak,
                            borderRadius: BorderRadius.circular(20),
                            child: Padding(
                              padding: const EdgeInsets.all(4.0),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.volume_up, size: 16, color: MitraConstants.textMuted),
                                  SizedBox(width: 4),
                                  Text(
                                    'Listen',
                                    style: TextStyle(fontSize: 11, color: MitraConstants.textMuted),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              if (isUser) ...[
                const SizedBox(width: 10),
                CircleAvatar(
                  radius: 16,
                  backgroundColor: MitraConstants.cardDark,
                  child: const Icon(Icons.person, size: 18, color: Colors.white70),
                ),
              ],
            ],
          ),
          if (message.pendingAction != null) ...[
            Padding(
              padding: const EdgeInsets.only(left: 42.0, top: 8.0),
              child: ActionConfirmationCard(
                action: message.pendingAction!,
                onConfirm: () => onActionResponse?.call(message.pendingAction!.actionId, true),
                onCancel: () => onActionResponse?.call(message.pendingAction!.actionId, false),
              ),
            ),
          ],
        ],
      ),
    ),
    );
  }
}
