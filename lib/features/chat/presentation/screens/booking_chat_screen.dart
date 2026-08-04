import 'package:flutter/material.dart';

import '../../../../core/di/service_locator.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../domain/chat_message.dart';
import '../controllers/booking_chat_controller.dart';

class BookingChatScreen extends StatefulWidget {
  const BookingChatScreen({required this.bookingId, super.key});

  final String bookingId;

  @override
  State<BookingChatScreen> createState() => _BookingChatScreenState();
}

class _BookingChatScreenState extends State<BookingChatScreen> {
  final TextEditingController _messageController = TextEditingController();
  late final BookingChatController _controller;
  late final AuthController _authController;

  @override
  void initState() {
    super.initState();
    _controller = serviceLocator<BookingChatController>();
    _authController = serviceLocator<AuthController>();
    _controller.addListener(_onControllerChanged);
    _listenForMessages();
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    _messageController.dispose();
    super.dispose();
  }

  void _listenForMessages() {
    final userId = _authController.currentUser?.uid;
    if (userId == null || userId.isEmpty) {
      return;
    }
    _controller.start(bookingId: widget.bookingId, userId: userId);
  }

  void _onControllerChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _sendMessage() async {
    if (_controller.isSending) {
      return;
    }
    final senderId = _authController.currentUser?.uid;
    if (senderId == null || senderId.trim().isEmpty) {
      _showMessage('Your session is unavailable. Sign in again.');
      return;
    }

    final error = await _controller.send(_messageController.text);
    if (!mounted) {
      return;
    }
    if (error == null) {
      _messageController.clear();
    } else {
      _showMessage(error);
    }
  }

  void _showMessage(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = _authController.currentUser?.uid;
    final messages = _controller.messages;
    final errorMessage = _controller.errorMessage;
    return Scaffold(
      appBar: AppBar(title: const Text('Booking Chat')),
      body: SafeArea(
        child: Column(
          children: [
            const _SafetyNotice(),
            Expanded(
              child: _controller.isLoading && messages.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : errorMessage != null && messages.isEmpty
                  ? _ChatError(
                      message: errorMessage,
                      onRetry: _listenForMessages,
                    )
                  : messages.isEmpty
                  ? const _EmptyChat()
                  : ListView.builder(
                      reverse: true,
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
                      itemCount: messages.length,
                      itemBuilder: (context, index) {
                        final message = messages[index];
                        return _MessageBubble(
                          message: message,
                          isMine: message.senderId == currentUserId,
                        );
                      },
                    ),
            ),
            if (errorMessage != null && messages.isNotEmpty)
              MaterialBanner(
                content: Text(errorMessage),
                actions: [
                  TextButton(
                    onPressed: _listenForMessages,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            _MessageComposer(
              controller: _messageController,
              isSending: _controller.isSending,
              onSend: _sendMessage,
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyNotice extends StatelessWidget {
  const _SafetyNotice();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        children: [
          Icon(Icons.shield_outlined, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'For safety, keep communication in Servly and do not share phone numbers.',
            ),
          ),
        ],
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message, required this.isMine});

  final ChatMessage message;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final local = message.createdAt.toLocal();
    final time =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 310),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
        decoration: BoxDecoration(
          color: isMine
              ? colors.primaryContainer
              : colors.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(17),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Align(alignment: Alignment.centerLeft, child: Text(message.text)),
            const SizedBox(height: 4),
            Text(time, style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    );
  }
}

class _MessageComposer extends StatelessWidget {
  const _MessageComposer({
    required this.controller,
    required this.isSending,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool isSending;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                enabled: !isSending,
                minLines: 1,
                maxLines: 4,
                maxLength: 1000,
                decoration: const InputDecoration(
                  hintText: 'Message about this booking',
                  counterText: '',
                ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton.filled(
              tooltip: 'Send message',
              onPressed: isSending ? null : onSend,
              icon: isSending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Text(
          'No messages yet. Use chat for details about this booking.',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

class _ChatError extends StatelessWidget {
  const _ChatError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_rounded, size: 48),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
