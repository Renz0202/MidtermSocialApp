import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NotificationService {
  static const String _notificationsKey = 'notifications';
  static final ValueNotifier<int> notificationsVersion = ValueNotifier<int>(0);

  static Future<List<Map<String, dynamic>>> getNotificationsForUser({
    required String username,
  }) async {
    final notifications = await _loadNotifications();
    final userNotifications = notifications
        .where((notification) => notification['recipient'] == username)
        .toList()
      ..sort(
        (left, right) =>
            _notificationTimestamp(right).compareTo(_notificationTimestamp(left)),
      );

    return userNotifications.map((item) => Map<String, dynamic>.from(item)).toList();
  }

  static Future<bool> hasUnreadNotifications({
    required String username,
  }) async {
    final notifications = await getNotificationsForUser(username: username);
    return notifications.any((notification) => notification['isSeen'] != true);
  }

  static Future<void> addFollowRequestNotification({
    required String toUsername,
    required String fromUsername,
    required String fromAvatar,
  }) async {
    final notifications = await _loadNotifications();
    final existingIndex = notifications.indexWhere(
      (notification) =>
          notification['recipient'] == toUsername &&
          notification['type'] == 'follow_request' &&
          notification['user'] == fromUsername,
    );

    final nextNotification = {
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'recipient': toUsername,
      'type': 'follow_request',
      'user': fromUsername,
      'avatar': fromAvatar,
      'message': 'wants to follow you',
      'createdAt': DateTime.now().toIso8601String(),
      'isSeen': false,
    };

    if (existingIndex >= 0) {
      notifications[existingIndex] = nextNotification;
    } else {
      notifications.add(nextNotification);
    }

    await _saveNotifications(notifications);
  }

  static Future<void> addFollowAcceptedNotification({
    required String toUsername,
    required String fromUsername,
    required String fromAvatar,
  }) async {
    final notifications = await _loadNotifications();
    final nextNotification = {
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'recipient': toUsername,
      'type': 'follow',
      'user': fromUsername,
      'avatar': fromAvatar,
      'message': 'accepted your follow request',
      'createdAt': DateTime.now().toIso8601String(),
      'isSeen': false,
    };
    notifications.add(nextNotification);
    await _saveNotifications(notifications);
  }

  static Future<void> addPostNotification({
    required String toUsername,
    required String fromUsername,
    required String fromAvatar,
    required String postId,
  }) async {
    final notifications = await _loadNotifications();
    // Avoid duplicate notifications for the same post/user pair.
    final existingIndex = notifications.indexWhere(
      (notification) =>
          notification['recipient'] == toUsername &&
          notification['type'] == 'post' &&
          notification['postId'] == postId &&
          notification['user'] == fromUsername,
    );

    final nextNotification = {
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'recipient': toUsername,
      'type': 'post',
      'postId': postId,
      'user': fromUsername,
      'avatar': fromAvatar,
      'message': 'posted a new update',
      'createdAt': DateTime.now().toIso8601String(),
      'isSeen': false,
    };

    if (existingIndex >= 0) {
      notifications[existingIndex] = nextNotification;
    } else {
      notifications.add(nextNotification);
    }

    await _saveNotifications(notifications);
  }

  static Future<void> addPostLikeNotification({
    required String toUsername,
    required String fromUsername,
    required String fromAvatar,
    required String postId,
  }) async {
    final notifications = await _loadNotifications();
    final existingIndex = notifications.indexWhere(
      (notification) =>
          notification['recipient'] == toUsername &&
          notification['type'] == 'like' &&
          notification['entityType'] == 'post' &&
          notification['user'] == fromUsername &&
          notification['postId'] == postId,
    );

    final nextNotification = {
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'recipient': toUsername,
      'type': 'like',
      'entityType': 'post',
      'postId': postId,
      'user': fromUsername,
      'avatar': fromAvatar,
      'message': 'liked your post',
      'createdAt': DateTime.now().toIso8601String(),
      'isSeen': false,
    };

    if (existingIndex >= 0) {
      notifications[existingIndex] = nextNotification;
    } else {
      notifications.add(nextNotification);
    }

    await _saveNotifications(notifications);
  }

  static Future<void> addFollowNotification({
    required String toUsername,
    required String fromUsername,
    required String fromAvatar,
  }) async {
    final notifications = await _loadNotifications();
    final existingIndex = notifications.indexWhere(
      (notification) =>
          notification['recipient'] == toUsername &&
          notification['type'] == 'follow' &&
          notification['user'] == fromUsername,
    );

    final nextNotification = {
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'recipient': toUsername,
      'type': 'follow',
      'user': fromUsername,
      'avatar': fromAvatar,
      'message': 'started following you',
      'createdAt': DateTime.now().toIso8601String(),
      'isSeen': false,
    };

    if (existingIndex >= 0) {
      notifications[existingIndex] = nextNotification;
    } else {
      notifications.add(nextNotification);
    }

    await _saveNotifications(notifications);
  }

  static Future<void> removeFollowRequestNotification({
    required String toUsername,
    required String fromUsername,
  }) async {
    final notifications = await _loadNotifications();
    notifications.removeWhere(
      (notification) =>
          notification['recipient'] == toUsername &&
          notification['type'] == 'follow_request' &&
          notification['user'] == fromUsername,
    );
    await _saveNotifications(notifications);
  }

  static Future<void> addStoryLikeNotification({
    required String toUsername,
    required String fromUsername,
    required String fromAvatar,
    required String storyId,
  }) async {
    final notifications = await _loadNotifications();
    final existingIndex = notifications.indexWhere(
      (notification) =>
          notification['recipient'] == toUsername &&
          notification['type'] == 'like' &&
          notification['entityType'] == 'story' &&
          notification['user'] == fromUsername &&
          notification['storyId'] == storyId,
    );

    final nextNotification = {
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'recipient': toUsername,
      'type': 'like',
      'entityType': 'story',
      'storyId': storyId,
      'user': fromUsername,
      'avatar': fromAvatar,
      'message': 'liked your story',
      'createdAt': DateTime.now().toIso8601String(),
      'isSeen': false,
    };

    if (existingIndex >= 0) {
      notifications[existingIndex] = nextNotification;
    } else {
      notifications.add(nextNotification);
    }

    await _saveNotifications(notifications);
  }

  static Future<void> addFriendNotification({
    required String toUsername,
    required String friendUsername,
    required String friendAvatar,
  }) async {
    final notifications = await _loadNotifications();
    final existingIndex = notifications.indexWhere(
      (notification) =>
          notification['recipient'] == toUsername &&
          notification['type'] == 'friend' &&
          notification['user'] == friendUsername,
    );

    final nextNotification = {
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'recipient': toUsername,
      'type': 'friend',
      'user': friendUsername,
      'avatar': friendAvatar,
      'message': 'You are now friends',
      'createdAt': DateTime.now().toIso8601String(),
      'isSeen': false,
    };

    if (existingIndex >= 0) {
      notifications[existingIndex] = nextNotification;
    } else {
      notifications.add(nextNotification);
    }

    await _saveNotifications(notifications);
  }

  static Future<void> removeStoryLikeNotification({
    required String toUsername,
    required String fromUsername,
    required String storyId,
  }) async {
    final notifications = await _loadNotifications();
    notifications.removeWhere(
      (notification) =>
          notification['recipient'] == toUsername &&
          notification['type'] == 'like' &&
          notification['entityType'] == 'story' &&
          notification['user'] == fromUsername &&
          notification['storyId'] == storyId,
    );
    await _saveNotifications(notifications);
  }

  static Future<void> dismissNotification(String id) async {
    final notifications = await _loadNotifications();
    notifications.removeWhere((notification) => notification['id'] == id);
    await _saveNotifications(notifications);
  }

  static Future<void> markAllSeenForUser({
    required String username,
  }) async {
    final notifications = await _loadNotifications();
    var changed = false;

    for (final notification in notifications) {
      if (notification['recipient'] == username && notification['isSeen'] != true) {
        notification['isSeen'] = true;
        changed = true;
      }
    }

    if (changed) {
      await _saveNotifications(notifications);
    }
  }

  static String formatRelativeTime(Map<String, dynamic> notification) {
    final timestamp = _notificationTimestamp(notification);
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

    return difference.inDays == 1 ? 'Yesterday' : '${difference.inDays} days ago';
  }

  static Future<List<Map<String, dynamic>>> _loadNotifications() async {
    final prefs = await SharedPreferences.getInstance();
    final rawNotifications = prefs.getString(_notificationsKey);

    if (rawNotifications == null) {
      return <Map<String, dynamic>>[];
    }

    return (jsonDecode(rawNotifications) as List<dynamic>)
        .map((item) => Map<String, dynamic>.from(item as Map<dynamic, dynamic>))
        .toList();
  }

  static Future<void> _saveNotifications(
    List<Map<String, dynamic>> notifications,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_notificationsKey, jsonEncode(notifications));
    notificationsVersion.value++;
  }

  static DateTime _notificationTimestamp(Map<String, dynamic> notification) {
    return DateTime.tryParse((notification['createdAt'] ?? '').toString()) ??
        DateTime.now();
  }
}
