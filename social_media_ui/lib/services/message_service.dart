import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'user_service.dart';

class MessageService {
  static const String _conversationsKey = 'conversations';
  static final ValueNotifier<int> inboxVersion = ValueNotifier<int>(0);

  static Future<List<Map<String, dynamic>>> getInboxThreads() async {
    final ownerUsername = await _getCurrentUsername();
    if (ownerUsername.isEmpty) {
      return <Map<String, dynamic>>[];
    }

    final conversations = await _loadConversationsForUser(ownerUsername);
    conversations.sort(
      (left, right) =>
          _lastMessageTimestamp(right).compareTo(_lastMessageTimestamp(left)),
    );

    return conversations.map(_toInboxThread).toList();
  }

  static Future<List<Map<String, dynamic>>> getMessagesForUser({
    required String username,
    String? avatarUrl,
  }) async {
    final ownerUsername = await _getCurrentUsername();
    if (ownerUsername.isEmpty) {
      return <Map<String, dynamic>>[];
    }

    final conversations = await _loadConversations();
    final conversation = _findConversation(
      conversations,
      ownerUsername,
      username,
    );
    bool changed = false;

    Map<String, dynamic> resolvedConversation;
    if (conversation == null) {
      resolvedConversation = _createConversation(
        ownerUsername: ownerUsername,
        username: username,
        avatarUrl: avatarUrl,
      );
      conversations.add(resolvedConversation);
      changed = true;
    } else {
      resolvedConversation = conversation;
      if (avatarUrl != null && avatarUrl.isNotEmpty) {
        resolvedConversation['avatar'] = avatarUrl;
        changed = true;
      }
    }

    if (changed) {
      await _saveConversations(conversations);
    }

    return _copyMessages(resolvedConversation);
  }

  static Future<void> sendMessage({
    required String username,
    required String avatarUrl,
    required String text,
    String? imageUrl,
  }) async {
    final message = text.trim();
    if (message.isEmpty && (imageUrl == null || imageUrl.isEmpty)) {
      return;
    }

    final ownerUsername = await _getCurrentUsername();
    if (ownerUsername.isEmpty) {
      return;
    }

    final conversations = await _loadConversations();
    final conversation = _findOrCreateConversation(
      conversations,
      ownerUsername,
      username,
      avatarUrl,
    );

    (conversation['messages'] as List<dynamic>).add(
      _createMessage(sender: 'user', text: message, imageUrl: imageUrl),
    );
    conversation['avatar'] = avatarUrl;
    conversation['unread'] = false;

    await _saveConversations(conversations);
  }

  static Future<void> receiveMessage({
    required String username,
    required String avatarUrl,
    required String text,
    String? imageUrl,
    bool unread = false,
  }) async {
    final message = text.trim();
    if (message.isEmpty && (imageUrl == null || imageUrl.isEmpty)) {
      return;
    }

    final ownerUsername = await _getCurrentUsername();
    if (ownerUsername.isEmpty) {
      return;
    }

    final conversations = await _loadConversations();
    final conversation = _findOrCreateConversation(
      conversations,
      ownerUsername,
      username,
      avatarUrl,
    );

    (conversation['messages'] as List<dynamic>).add(
      _createMessage(sender: 'recipient', text: message, imageUrl: imageUrl),
    );
    conversation['avatar'] = avatarUrl;
    conversation['unread'] = unread;

    await _saveConversations(conversations);
  }

  static Future<void> markAsRead(String username) async {
    final ownerUsername = await _getCurrentUsername();
    if (ownerUsername.isEmpty) {
      return;
    }

    final conversations = await _loadConversations();
    final conversation = _findConversation(
      conversations,
      ownerUsername,
      username,
    );
    if (conversation == null || conversation['unread'] != true) {
      return;
    }

    conversation['unread'] = false;
    await _saveConversations(conversations);
  }

  static String formatMessageTime(Map<String, dynamic> message) {
    return _formatClock(_messageTimestamp(message));
  }

  static Future<List<Map<String, dynamic>>> _loadConversations() async {
    final prefs = await SharedPreferences.getInstance();
    final rawConversations = prefs.getString(_conversationsKey);

    if (rawConversations == null) {
      return <Map<String, dynamic>>[];
    }

    return (jsonDecode(rawConversations) as List<dynamic>)
        .map(
      (item) => Map<String, dynamic>.from(item as Map<dynamic, dynamic>),
    )
        .map((conversation) {
      final messages = (conversation['messages'] as List<dynamic>? ?? [])
          .map((message) => Map<String, dynamic>.from(message))
          .toList();

      return {
        ...conversation,
        'messages': messages,
      };
    }).toList();
  }

  static Future<List<Map<String, dynamic>>> _loadConversationsForUser(
    String ownerUsername,
  ) async {
    final conversations = await _loadConversations();
    return conversations
        .where((conversation) => conversation['owner'] == ownerUsername)
        .toList();
  }

  static Future<void> _saveConversations(
    List<Map<String, dynamic>> conversations,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_conversationsKey, jsonEncode(conversations));
    inboxVersion.value++;
  }

  static Map<String, dynamic>? _findConversation(
    List<Map<String, dynamic>> conversations,
    String ownerUsername,
    String username,
  ) {
    for (final conversation in conversations) {
      if (conversation['owner'] == ownerUsername &&
          conversation['user'] == username) {
        return conversation;
      }
    }

    return null;
  }

  static Map<String, dynamic> _findOrCreateConversation(
    List<Map<String, dynamic>> conversations,
    String ownerUsername,
    String username,
    String avatarUrl,
  ) {
    final existingConversation = _findConversation(
      conversations,
      ownerUsername,
      username,
    );
    if (existingConversation != null) {
      return existingConversation;
    }

    final conversation = _createConversation(
      ownerUsername: ownerUsername,
      username: username,
      avatarUrl: avatarUrl,
    );
    conversations.add(conversation);
    return conversation;
  }

  static Map<String, dynamic> _createConversation({
    required String ownerUsername,
    required String username,
    String? avatarUrl,
    bool isOnline = false,
    bool unread = false,
    List<Map<String, dynamic>> messages = const [],
  }) {
    return {
      'owner': ownerUsername,
      'user': username,
      'avatar': avatarUrl ?? 'https://i.pravatar.cc/150?u=$username',
      'isOnline': isOnline,
      'unread': unread,
      'messages': messages
          .map((message) => Map<String, dynamic>.from(message))
          .toList(),
    };
  }

  static Map<String, dynamic> _createMessage({
    required String sender,
    required String text,
    String? imageUrl,
    DateTime? timestamp,
  }) {
    final resolvedTimestamp = timestamp ?? DateTime.now();

    return {
      'sender': sender,
      'text': text,
      'imageUrl': imageUrl,
      'timestamp': resolvedTimestamp.toIso8601String(),
    };
  }

  static DateTime _messageTimestamp(Map<String, dynamic> message) {
    return DateTime.tryParse((message['timestamp'] ?? '').toString()) ??
        DateTime.now();
  }

  static DateTime _lastMessageTimestamp(Map<String, dynamic> conversation) {
    final messages = _copyMessages(conversation);
    if (messages.isEmpty) {
      return DateTime.fromMillisecondsSinceEpoch(0);
    }

    return _messageTimestamp(messages.last);
  }

  static List<Map<String, dynamic>> _copyMessages(
    Map<String, dynamic> conversation,
  ) {
    return (conversation['messages'] as List<dynamic>? ?? [])
        .map((message) => Map<String, dynamic>.from(message))
        .toList();
  }

  static Map<String, dynamic> _toInboxThread(
      Map<String, dynamic> conversation) {
    final messages = _copyMessages(conversation);
    final lastMessage = messages.isEmpty
        ? _createMessage(sender: 'recipient', text: 'Start chatting')
        : messages.last;
    final isOnline = conversation['isOnline'] == true;

    return {
      'user': conversation['user'],
      'avatar': conversation['avatar'],
      'message': lastMessage['text'],
      'unread': conversation['unread'] == true,
      'time': isOnline
          ? 'Online'
          : _formatRelativeTime(_messageTimestamp(lastMessage)),
      'isOnline': isOnline,
    };
  }

  static String _formatClock(DateTime timestamp) {
    final hour = timestamp.hour.toString().padLeft(2, '0');
    final minute = timestamp.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }

  static String _formatRelativeTime(DateTime timestamp) {
    final difference = DateTime.now().difference(timestamp);

    if (difference.inMinutes < 1) {
      return 'Now';
    }
    if (difference.inMinutes < 60) {
      return '${difference.inMinutes} min ago';
    }
    if (difference.inHours < 24) {
      return difference.inHours == 1
          ? '1 hour ago'
          : '${difference.inHours} hours ago';
    }

    return difference.inDays == 1
        ? 'Yesterday'
        : '${difference.inDays} days ago';
  }

  static Future<String> _getCurrentUsername() async {
    final currentUser = await UserService.getCurrentUser();
    return (currentUser?['username'] ?? '').toString().trim();
  }
}
