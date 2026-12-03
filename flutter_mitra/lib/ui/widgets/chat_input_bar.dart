import 'package:flutter/material.dart';
import '../../core/constants.dart';

class ChatInputBar extends StatefulWidget {
  final Function(String text) onSendMessage;
  final VoidCallback onStartVoice;
  final VoidCallback onStopVoice;
  final bool isListening;

  const ChatInputBar({
    super.key,
    required this.onSendMessage,
    required this.onStartVoice,
    required this.onStopVoice,
    this.isListening = false,
  });

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  final TextEditingController _controller = TextEditingController();

  void _submit() {
    final text = _controller.text.trim();
    if (text.isNotEmpty) {
      widget.onSendMessage(text);
      _controller.clear();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: const BoxDecoration(
        color: MitraConstants.surfaceDark,
        border: Border(top: BorderSide(color: MitraConstants.borderDark, width: 1)),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: MitraConstants.cardDark,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: MitraConstants.borderDark),
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 14),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        style: const TextStyle(color: Colors.white, fontSize: 14),
                        decoration: const InputDecoration(
                          hintText: 'Ask Mitra anything...',
                          hintStyle: TextStyle(color: MitraConstants.textMuted, fontSize: 14),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.symmetric(vertical: 10),
                        ),
                        onSubmitted: (_) => _submit(),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        widget.isListening ? Icons.mic : Icons.mic_none,
                        color: widget.isListening ? Colors.redAccent : MitraConstants.textMuted,
                      ),
                      onPressed: () {
                        if (widget.isListening) {
                          widget.onStopVoice();
                        } else {
                          widget.onStartVoice();
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: [MitraConstants.primaryIndigo, MitraConstants.accentCyan],
                ),
              ),
              child: IconButton(
                icon: const Icon(Icons.arrow_upward, color: Colors.white, size: 20),
                onPressed: _submit,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
