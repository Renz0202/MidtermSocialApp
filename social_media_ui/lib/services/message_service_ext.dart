import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

class MessageServiceExt {
  static Future<bool> hasUnreadMessages(String username) async {
    final prefs = await SharedPreferences.getInstance();
    final rawConversations = prefs.getString('conversations');
    if (rawConversations == null || rawConversations.isEmpty) return false;

    List<dynamic> conversations;
    try {
      conversations = jsonDecode(rawConversations) as List<dynamic>;
    } catch (_) {
      return false;
    }

    for (final conv in conversations) {
      if (conv is! Map) continue;
      final owner = (conv['owner'] ?? '').toString();
      final unread = conv['unread'] == true;
      if (owner == username && unread) return true;
    }
    return false;
  }
}
