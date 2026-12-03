import 'package:flutter/material.dart';
import '../../core/constants.dart';
import '../../models/chat_message.dart';

class ActionConfirmationCard extends StatelessWidget {
  final PendingActionInfo action;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  const ActionConfirmationCard({
    super.key,
    required this.action,
    required this.onConfirm,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final isConfirmed = action.status == 'confirmed';
    final isCancelled = action.status == 'cancelled';
    final isPending = action.status == 'pending';

    final isWhatsApp = action.channel.toLowerCase() == 'whatsapp';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF161F33),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isConfirmed
              ? MitraConstants.accentGreen
              : (isCancelled ? Colors.redAccent : MitraConstants.accentCyan),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isWhatsApp ? Icons.chat : Icons.email,
                color: isWhatsApp ? const Color(0xFF25D366) : MitraConstants.accentCyan,
                size: 18,
              ),
              const SizedBox(width: 8),
              Text(
                'Approval Required: ${action.channel.toUpperCase()}',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                ),
              ),
              const Spacer(),
              if (isConfirmed)
                const Chip(
                  label: Text('Sent', style: TextStyle(fontSize: 10, color: Colors.white)),
                  backgroundColor: MitraConstants.accentGreen,
                  padding: EdgeInsets.zero,
                )
              else if (isCancelled)
                const Chip(
                  label: Text('Cancelled', style: TextStyle(fontSize: 10, color: Colors.white)),
                  backgroundColor: Colors.redAccent,
                  padding: EdgeInsets.zero,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Recipient: ${action.recipient}',
            style: const TextStyle(color: MitraConstants.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              '"${action.previewText}"',
              style: const TextStyle(
                color: MitraConstants.textLight,
                fontStyle: FontStyle.italic,
                fontSize: 13,
              ),
            ),
          ),
          if (isPending) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onCancel,
                  child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
                ),
                const SizedBox(width: 8),
                ElevatedButton.icon(
                  onPressed: onConfirm,
                  icon: const Icon(Icons.send, size: 14),
                  label: const Text('Send Now'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isWhatsApp ? const Color(0xFF25D366) : MitraConstants.primaryIndigo,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
