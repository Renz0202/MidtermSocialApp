import 'package:flutter/material.dart';

import '../services/message_service.dart';
import '../services/notification_service.dart';
import '../services/user_service.dart';
import 'chat_screen.dart';
import 'profile_screen.dart';

class InboxScreen extends StatefulWidget {
  final int initialTabIndex;
  final bool showNotificationsTab;
  final bool showMessagesTab;

  const InboxScreen({
    super.key,
    this.initialTabIndex = 0,
    this.showNotificationsTab = true,
    this.showMessagesTab = true,
  });

  @override
  State<InboxScreen> createState() => _InboxScreenState();
}

class _InboxScreenState extends State<InboxScreen>
    with SingleTickerProviderStateMixin {
  String _searchQuery = '';
  List<Map<String, dynamic>> _friends = [];

  TabController? _tabController;
  final List<Map<String, dynamic>> _notifications = [];
  final List<Map<String, dynamic>> _messages = [];
  List<String> _followingUsernames = <String>[];
  bool _isLoadingNotifications = true;
  bool _isLoadingMessages = true;

  @override
  void initState() {
    super.initState();
    if (widget.showNotificationsTab && widget.showMessagesTab) {
      _tabController = TabController(
        length: 2,
        vsync: this,
        initialIndex: widget.initialTabIndex < 0
            ? 0
            : widget.initialTabIndex > 1
                ? 1
                : widget.initialTabIndex,
      );
    }
    MessageService.inboxVersion.addListener(_handleInboxChanged);
    NotificationService.notificationsVersion
        .addListener(_handleNotificationChanged);
    _loadData();
    if (widget.showNotificationsTab && !widget.showMessagesTab) {
      _markNotificationsSeen();
    }
  }

  @override
  void dispose() {
    MessageService.inboxVersion.removeListener(_handleInboxChanged);
    NotificationService.notificationsVersion.removeListener(
      _handleNotificationChanged,
    );
    _tabController?.dispose();
    super.dispose();
  }

  void _handleInboxChanged() {
    _loadMessages();
  }

  void _handleNotificationChanged() {
    _loadNotifications();
  }

  Future<void> _loadData() async {
    await Future.wait([
      _loadNotifications(),
      _loadMessages(),
    ]);
  }

  Future<void> _markNotificationsSeen() async {
    final currentUser = await UserService.getCurrentUser();
    final currentUsername = (currentUser?['username'] ?? '').toString();
    if (currentUsername.isEmpty) {
      return;
    }

    await NotificationService.markAllSeenForUser(username: currentUsername);
  }

  Future<void> _loadNotifications() async {
    final currentUser = await UserService.getCurrentUser();
    final currentUsername = (currentUser?['username'] ?? '').toString();
    final notifications = currentUsername.isEmpty
        ? <Map<String, dynamic>>[]
        : await NotificationService.getNotificationsForUser(
            username: currentUsername,
          );

    if (!mounted) {
      return;
    }

    setState(() {
      _notifications
        ..clear()
        ..addAll(notifications);
      _followingUsernames = List<String>.from(
        currentUser?['following'] ?? const <String>[],
      );
      _isLoadingNotifications = false;
    });
  }

  Future<void> _loadMessages() async {
    final messages = await MessageService.getInboxThreads();
    if (!mounted) {
      return;
    }

    setState(() {
      _messages
        ..clear()
        ..addAll(messages);
      _isLoadingMessages = false;
    });
  }

  IconData _getNotificationIcon(String type) {
    switch (type) {
      case 'like':
        return Icons.favorite;
      case 'comment':
        return Icons.chat_bubble;
      case 'follow':
        return Icons.person_add;
      case 'follow_request':
        return Icons.person_add_alt;
      case 'friend':
        return Icons.people;
      default:
        return Icons.notifications;
    }
  }

  Color _getNotificationColor(String type) {
    switch (type) {
      case 'like':
        return Colors.red;
      case 'comment':
        return Colors.blue;
      case 'follow':
        return Colors.purple;
      case 'follow_request':
        return Colors.orange;
      case 'friend':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Future<void> _openConversation(Map<String, dynamic> message) async {
    await MessageService.markAsRead(message['user'].toString());
    if (!mounted) {
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          username: message['user'].toString(),
          avatarUrl: message['avatar'].toString(),
        ),
      ),
    );
    await _loadMessages();
  }

  Future<void> _followBack(Map<String, dynamic> notification) async {
    final username = notification['user'].toString();
    final avatarUrl = notification['avatar']?.toString() ?? '';
    if (!_followingUsernames.contains(username)) {
      await UserService.acceptFollowRequest(username);
      await MessageService.sendMessage(
        username: username,
        avatarUrl: avatarUrl,
        text: 'Thanks for connecting!',
      );
    }
    await NotificationService.dismissNotification(
        notification['id'].toString());
    await _loadNotifications();

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('You followed back $username')));
  }

  Future<void> _cancelNotification(Map<String, dynamic> notification) async {
    await NotificationService.dismissNotification(
        notification['id'].toString());
    await _loadNotifications();
  }

  Future<void> _acceptFollowRequest(Map<String, dynamic> notification) async {
    final fromUser = notification['user'].toString();
    await UserService.acceptFollowRequest(fromUser);
    await NotificationService.dismissNotification(notification['id'].toString());
    await _loadNotifications();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Accepted $fromUser')),
    );
  }

  Future<void> _ignoreFollowRequest(Map<String, dynamic> notification) async {
    final fromUser = notification['user'].toString();
    await UserService.ignoreFollowRequest(fromUser);
    await NotificationService.dismissNotification(notification['id'].toString());
    await _loadNotifications();
  }

  String get _screenTitle {
    if (widget.showNotificationsTab && !widget.showMessagesTab) {
      return 'Notifications';
    }
    if (!widget.showNotificationsTab && widget.showMessagesTab) {
      return 'Messages';
    }
    return 'Inbox';
  }

  Widget _buildNotificationsList() {
    if (_isLoadingNotifications) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_notifications.isEmpty) {
      return const Center(
        child: Text(
          'No notifications yet',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return ListView.builder(
      itemCount: _notifications.length,
      itemBuilder: (context, index) {
        final notif = _notifications[index];
        final isFollowNotification = notif['type'] == 'follow';
        final isFollowRequest = notif['type'] == 'follow_request';
        final alreadyFollowing = _followingUsernames.contains(
          notif['user'].toString(),
        );

        return ListTile(
          leading: GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ProfileScreen(
                    viewedUsername: notif['user'].toString(),
                  ),
                ),
              );
            },
            child: Stack(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundImage: NetworkImage(notif['avatar'].toString()),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: _getNotificationColor(notif['type'].toString()),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      _getNotificationIcon(notif['type'].toString()),
                      color: Colors.white,
                      size: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
          title: RichText(
            text: TextSpan(
              style: const TextStyle(color: Colors.white, fontSize: 14),
              children: [
                TextSpan(
                  text: notif['user'].toString(),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                TextSpan(text: ' ${notif['message']}'),
              ],
            ),
          ),
          subtitle: Text(
            NotificationService.formatRelativeTime(notif),
            style: const TextStyle(color: Colors.grey, fontSize: 12),
          ),
          trailing: isFollowRequest
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton(
                      onPressed: () => _acceptFollowRequest(notif),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFD1D1D),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      child: const Text('Accept', style: TextStyle(fontSize: 11)),
                    ),
                    TextButton(
                      onPressed: () => _ignoreFollowRequest(notif),
                      child: const Text('Ignore'),
                    ),
                  ],
                )
              : isFollowNotification
                  ? SizedBox(
                      width: 150,
                      child: alreadyFollowing
                          ? Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: () => _cancelNotification(notif),
                                child: const Text('Cancel'),
                              ),
                            )
                          : Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: () => _followBack(notif),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFFFD1D1D),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    child: const Text(
                                      'Follow back',
                                      style: TextStyle(fontSize: 11),
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () => _cancelNotification(notif),
                                  child: const Text('Cancel'),
                                ),
                              ],
                            ),
                    )
                  : const SizedBox.shrink(),
        );
      },
    );
  }

  Widget _buildMessagesList() {
    if (_isLoadingMessages) {
      return const Center(child: CircularProgressIndicator());
    }

    final filteredMessages = _searchQuery.isEmpty
        ? _messages
        : _messages.where((msg) {
            final user = msg['user']?.toString().toLowerCase() ?? '';
            final message = msg['message']?.toString().toLowerCase() ?? '';
            return user.contains(_searchQuery.toLowerCase()) ||
                message.contains(_searchQuery.toLowerCase());
          }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: TextField(
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Search messages',
              hintStyle: const TextStyle(color: Colors.grey),
              prefixIcon: const Icon(Icons.search, color: Colors.grey),
              filled: true,
              fillColor: Colors.grey[900],
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(24),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
            onChanged: (value) {
              setState(() {
                _searchQuery = value;
              });
            },
          ),
        ),
        if (_friends.isNotEmpty)
          SizedBox(
            height: 70,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _friends.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (context, index) {
                final friend = _friends[index];
                return GestureDetector(
                  onTap: () {
                    // Open chat with friend
                    final msg = _messages.firstWhere(
                      (m) => m['user'] == friend['username'],
                      orElse: () => {
                        'user': friend['username'],
                        'avatar': friend['avatar'],
                        'message': '',
                      },
                    );
                    _openConversation(msg);
                  },
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 24,
                        backgroundImage: NetworkImage(friend['avatar'] ?? ''),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        friend['username'] ?? '',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        Expanded(
          child: filteredMessages.isEmpty
              ? const Center(
                  child: Text(
                    'No messages yet',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              : ListView.builder(
                  itemCount: filteredMessages.length,
                  itemBuilder: (context, index) {
                    final msg = filteredMessages[index];
                    final isOnline = msg['isOnline'] == true;

                    return ListTile(
                      leading: CircleAvatar(
                        radius: 24,
                        backgroundImage: NetworkImage(msg['avatar'].toString()),
                      ),
                      title: Row(
                        children: [
                          Text(
                            msg['user'].toString(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          if (isOnline)
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: Colors.green,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      subtitle: Text(
                        msg['message'].toString(),
                        style: const TextStyle(color: Colors.grey),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (msg['unread'] == true)
                            Container(
                              width: 10,
                              height: 10,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFD1D1D),
                                shape: BoxShape.circle,
                              ),
                            ),
                          const SizedBox(width: 8),
                          Text(
                            isOnline ? '' : msg['time'].toString(),
                            style: const TextStyle(
                              color: Colors.grey,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      onTap: () => _openConversation(msg),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Text(
          _screenTitle,
          style:
              const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        bottom: widget.showNotificationsTab && widget.showMessagesTab
            ? TabBar(
                controller: _tabController,
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.grey,
                tabs: const [
                  Tab(text: 'Notifications'),
                  Tab(text: 'Messages'),
                ],
              )
            : null,
      ),
      body: widget.showNotificationsTab && widget.showMessagesTab
          ? TabBarView(
              controller: _tabController,
              children: [
                _buildNotificationsList(),
                _buildMessagesList(),
              ],
            )
          : widget.showNotificationsTab
              ? _buildNotificationsList()
              : _buildMessagesList(),
    );
  }
}
