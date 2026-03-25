class Story {
  final String id;
  final String username;
  final String userAvatar;
  final String imageUrl;
  final DateTime timestamp;
  final bool viewed;
  final bool isHighlighted;

  Story({
    required this.id,
    required this.username,
    required this.userAvatar,
    required this.imageUrl,
    required this.timestamp,
    this.viewed = false,
    this.isHighlighted = false,
  });

  Story copyWith({
    String? id,
    String? username,
    String? userAvatar,
    String? imageUrl,
    DateTime? timestamp,
    bool? viewed,
    bool? isHighlighted,
  }) {
    return Story(
      id: id ?? this.id,
      username: username ?? this.username,
      userAvatar: userAvatar ?? this.userAvatar,
      imageUrl: imageUrl ?? this.imageUrl,
      timestamp: timestamp ?? this.timestamp,
      viewed: viewed ?? this.viewed,
      isHighlighted: isHighlighted ?? this.isHighlighted,
    );
  }

  factory Story.fromMap(Map<String, dynamic> map) {
    return Story(
      id: (map['id'] ?? '').toString(),
      username: (map['username'] ?? 'user').toString(),
      userAvatar: (map['userAvatar'] ?? 'https://i.pravatar.cc/150?img=10')
          .toString(),
      imageUrl: (map['imageUrl'] ?? '').toString(),
      timestamp: DateTime.tryParse((map['timestamp'] ?? '').toString()) ??
          DateTime.now(),
      viewed: map['viewed'] == true,
      isHighlighted: map['isHighlighted'] == true,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'username': username,
      'userAvatar': userAvatar,
      'imageUrl': imageUrl,
      'timestamp': timestamp.toIso8601String(),
      'viewed': viewed,
      'isHighlighted': isHighlighted,
    };
  }
}
