class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.text,
    required this.createdAt,
    this.readBy = const <String>[],
  });

  final String id;
  final String senderId;
  final String text;
  final DateTime createdAt;
  final List<String> readBy;
}
