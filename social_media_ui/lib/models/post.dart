import 'package:cloud_firestore/cloud_firestore.dart';

import 'post_comment.dart';

class Post {
  final String username;
  final String userAvatar;
  final String contentText;
  final String? imageUrl;
  final String? videoUrl;
  final int postType;
  final String? id;
  final DateTime? timestamp;
  final int likes;
  final List<String> likedBy;
  final List<PostComment> comments;

  Post({
    required this.username,
    required this.userAvatar,
    required this.contentText,
    this.imageUrl,
    this.videoUrl,
    required this.postType,
    this.id,
    this.timestamp,
    this.likes = 0,
    this.likedBy = const [],
    this.comments = const [],
  });

  factory Post.fromMap(Map<String, dynamic> map) {
    final likedBy = List<String>.from(map['likedBy'] ?? const <String>[]);
    final commentsRaw = map['comments'];
    final comments = commentsRaw is List
        ? commentsRaw
            .whereType<dynamic>()
            .map(
              (comment) => PostComment.fromMap(
                Map<String, dynamic>.from(comment as Map),
              ),
            )
            .toList()
        : <PostComment>[];

    return Post(
      username: map['username'] ?? 'unknown_user',
      userAvatar: map['userAvatar'] ?? 'https://i.pravatar.cc/150?img=10',
      contentText: map['contentText'] ?? '',
      imageUrl: map['imageUrl'],
      videoUrl: map['videoUrl'],
      postType: map['postType'] ?? (map['videoUrl'] != null ? 2 : 1),
      id: map['id']?.toString(),
      timestamp: map['timestamp'] == null
          ? null
          : DateTime.tryParse(map['timestamp'].toString()) ??
              (map['timestamp'] is Timestamp
                  ? (map['timestamp'] as Timestamp).toDate()
                  : null),
      likes: _asInt(map['likes']) ?? likedBy.length,
      likedBy: likedBy,
      comments: comments,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'username': username,
      'userAvatar': userAvatar,
      'contentText': contentText,
      'imageUrl': imageUrl,
      'videoUrl': videoUrl,
      'postType': postType,
      'id': id,
      'timestamp': timestamp?.toIso8601String(),
      'likes': likes,
      'likedBy': likedBy,
      'comments': comments.map((comment) => comment.toMap()).toList(),
    };
  }

  static int? _asInt(dynamic value) {
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return null;
  }
}
