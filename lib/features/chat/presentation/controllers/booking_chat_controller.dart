import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/services/firestore_chat_service.dart';
import '../../domain/chat_message.dart';

class BookingChatController extends ChangeNotifier {
  BookingChatController({required FirestoreChatService chatService})
    : _chatService = chatService;

  final FirestoreChatService _chatService;
  StreamSubscription<List<ChatMessage>>? _subscription;
  List<ChatMessage> _messages = const [];
  bool _isLoading = false;
  bool _isSending = false;
  String? _errorMessage;
  String? _bookingId;
  String? _userId;

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  bool get isLoading => _isLoading;
  bool get isSending => _isSending;
  String? get errorMessage => _errorMessage;

  Future<void> start({
    required String bookingId,
    required String userId,
  }) async {
    await _subscription?.cancel();
    _bookingId = bookingId;
    _userId = userId;
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();
    _subscription = _chatService
        .watchMessages(bookingId: bookingId)
        .listen(
          (messages) {
            _messages = messages;
            _isLoading = false;
            _errorMessage = null;
            notifyListeners();
            unawaited(
              _chatService
                  .markMessagesRead(
                    bookingId: bookingId,
                    userId: userId,
                  )
                  .catchError((_) {}),
            );
          },
          onError: (_) {
            _isLoading = false;
            _errorMessage =
                'Messages are temporarily unavailable. Check your connection and retry.';
            notifyListeners();
          },
        );
  }

  Future<String?> send(String text) async {
    if (_isSending) {
      return null;
    }
    final bookingId = _bookingId;
    final userId = _userId;
    if (bookingId == null || userId == null) {
      return 'Your chat session is unavailable. Reopen the booking and try again.';
    }
    _isSending = true;
    notifyListeners();
    try {
      await _chatService.sendMessage(
        bookingId: bookingId,
        senderId: userId,
        text: text,
      );
      return null;
    } on ChatServiceException catch (error) {
      return error.message;
    } catch (_) {
      return 'Unable to send this message. Check your connection and retry.';
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _subscription?.cancel();
    super.dispose();
  }
}
