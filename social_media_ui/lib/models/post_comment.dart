class PostComment {
  final String id;
  final String username;
  final String avatar;
  final String text;
  final DateTime timestamp;

  PostComment({
    required this.id,
    required this.username,
    required this.avatar,
    required this.text,
    required this.timestamp,
  });

  factory PostComment.fromMap(Map<String, dynamic> map) {
    return PostComment(
      id: (map['id'] ?? '').toString(),
      username: (map['username'] ?? 'user').toString(),
      avatar: (map['avatar'] ?? 'https://i.pravatar.cc/150?img=10').toString(),
      text: (map['text'] ?? '').toString(),
      timestamp: DateTime.tryParse((map['timestamp'] ?? '').toString()) ??
          DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'username': username,
      'avatar': avatar,
      'text': text,
      'timestamp': timestamp.toIso8601String(),
    };
  }
}
