import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/post.dart';
import '../models/story.dart';
import '../services/notification_service.dart';
import '../services/post_service.dart';
import '../services/story_service.dart';
import '../services/user_service.dart';
import '../utils/media_helper.dart';
import '../widgets/instagram_post.dart';
import '../widgets/tiktok_post.dart';
import '../services/message_service_ext.dart';
import 'add_post_screen.dart';
import 'inbox_screen.dart';
import 'profile_screen.dart';
import 'search_screen.dart';
import 'story_view_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ImagePicker _picker = ImagePicker();

  List<Post> _posts = [];
  List<Story> _stories = [];
  Map<String, dynamic>? _currentUser;
  StreamSubscription<List<Post>>? _postSubscription;
  StreamSubscription<List<Story>>? _storySubscription;
  Timer? _clockTimer;
  Timer? _presenceTimer;
  DateTime _now = DateTime.now();
  Map<String, bool> _onlineMap = {};
  bool _hasUnreadNotifications = false;
  bool _hasUnreadMessages = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _startClock();
    NotificationService.notificationsVersion.addListener(
      _handleNotificationsChanged,
    );
    _loadData();
  }

  @override
  void dispose() {
    NotificationService.notificationsVersion.removeListener(
      _handleNotificationsChanged,
    );
    _postSubscription?.cancel();
    _storySubscription?.cancel();
    _clockTimer?.cancel();
    _presenceTimer?.cancel();
    super.dispose();
  }

  void _handleNotificationsChanged() {
    _loadUnreadNotificationState();
    _loadUnreadMessageState();
  }

  void _startClock() {
    _now = DateTime.now();
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _now = DateTime.now());
    });
  }

  void _startPresenceHeartbeats() {
    _presenceTimer?.cancel();
    _presenceTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      UserService.setCurrentUserOnlineStatus(true);
      _refreshOnlineMap();
    });
    UserService.setCurrentUserOnlineStatus(true);
  }

  Future<void> _loadUnreadMessageState() async {
    final username = (_currentUser?['username'] ?? '').toString().trim();
    if (username.isEmpty) {
      if (!mounted) return;
      setState(() {
        _hasUnreadMessages = false;
      });
      return;
    }
    // Use MessageServiceExt to check for unread messages
    final hasUnread = await MessageServiceExt.hasUnreadMessages(username);
    if (!mounted) return;
    setState(() {
      _hasUnreadMessages = hasUnread;
    });
  }

  Future<void> _loadData() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final currentUser = await UserService.getCurrentUser()
          .timeout(const Duration(seconds: 8), onTimeout: () => null);
      final currentUsername = (currentUser?['username'] ?? '').toString();
      final hasUnreadNotifications = currentUsername.isEmpty
          ? false
          : await NotificationService.hasUnreadNotifications(
              username: currentUsername,
            ).timeout(const Duration(seconds: 8), onTimeout: () => false);

      if (mounted) {
        setState(() {
          _currentUser = currentUser;
          _hasUnreadNotifications = hasUnreadNotifications;
        });
      }
      _startPostStream();
      _startStoryStream();
      await _loadUnreadMessageState();
      _startPresenceHeartbeats();
      await _refreshOnlineMap();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load feed: $e'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _startPostStream() {
    _postSubscription?.cancel();
    _postSubscription = PostService.streamAllPosts().listen(
      (posts) {
        if (!mounted) return;
        setState(() {
          _posts = posts;
          _isLoading = false;
        });
        _refreshOnlineMapFromUsernames(
          posts.map((p) => p.username).toSet(),
        );
      },
      onError: (_) async {
        final fallbackPosts = await PostService.getAllPosts();
        if (!mounted) return;
        setState(() {
          _posts = fallbackPosts;
          _isLoading = false;
        });
        _refreshOnlineMapFromUsernames(
          fallbackPosts.map((p) => p.username).toSet(),
        );
      },
    );
  }

  void _startStoryStream() {
    _storySubscription?.cancel();
    _storySubscription = StoryService.streamStories().listen(
      (stories) {
        if (!mounted) return;
        final following =
            List<String>.from(_currentUser?['following'] ?? const []);
        final currentUsername = (_currentUser?['username'] ?? '').toString();
        final visibleStories = stories
            .where(
              (story) =>
                  story.username == currentUsername ||
                  following.contains(story.username),
            )
            .toList();
        setState(() {
          _stories = visibleStories;
        });
        _refreshOnlineMapFromUsernames(
          visibleStories.map((s) => s.username).toSet(),
        );
      },
      onError: (_) async {
        final fallbackStories = await StoryService.getStories();
        if (!mounted) return;
        final following =
            List<String>.from(_currentUser?['following'] ?? const []);
        final currentUsername = (_currentUser?['username'] ?? '').toString();
        final visibleStories = fallbackStories
            .where(
              (story) =>
                  story.username == currentUsername ||
                  following.contains(story.username),
            )
            .toList();
        setState(() {
          _stories = visibleStories;
        });
        _refreshOnlineMapFromUsernames(
          visibleStories.map((s) => s.username).toSet(),
        );
      },
    );
  }

  Future<void> _refreshOnlineMap() async {
    final usernames = <String>{};
    usernames.addAll(_posts.map((p) => p.username));
    usernames.addAll(_stories.map((s) => s.username));
    await _refreshOnlineMapFromUsernames(usernames);
  }

  Future<void> _refreshOnlineMapFromUsernames(
      Set<String> usernames) async {
    if (usernames.isEmpty) return;
    final users = await UserService.getUsers();
    final Map<String, bool> next = {};
    for (final user in users) {
      final username = (user['username'] ?? '').toString();
      if (usernames.contains(username)) {
        next[username] = UserService.isUserOnline(user);
      }
    }
    if (!mounted) return;
    setState(() {
      _onlineMap = {..._onlineMap, ...next};
    });
  }

  String get _displayName {
    final name = (_currentUser?['displayName'] ??
            _currentUser?['username'] ??
            'there')
        .toString()
        .trim();
    return name.isEmpty ? 'there' : name;
  }

  String get _greetingLine {
    final hour = _now.hour;
    if (hour < 12) return 'Good morning';
    if (hour < 18) return 'Good afternoon';
    return 'Good evening';
  }

  String _formatClock(DateTime time) {
    final hour = time.hour % 12 == 0 ? 12 : time.hour % 12;
    final minute = time.minute.toString().padLeft(2, '0');
    final amPm = time.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$minute $amPm';
  }

  Future<void> _loadUnreadNotificationState() async {
    final username = (_currentUser?['username'] ?? '').toString().trim();
    if (username.isEmpty) {
      if (!mounted) {
        return;
      }

      setState(() {
        _hasUnreadNotifications = false;
      });
      return;
    }

    final hasUnreadNotifications =
        await NotificationService.hasUnreadNotifications(
      username: username,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _hasUnreadNotifications = hasUnreadNotifications;
    });
  }

  Future<void> _refreshFeed() async {
    await _loadData();
  }

  Future<void> _addStory() async {
    if (_currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to add a story.')),
      );
      return;
    }

    final image = await _picker.pickImage(source: ImageSource.gallery);
    if (image == null) {
      return;
    }

    final bytes = await image.readAsBytes();
    final story = Story(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      username: _currentUser!['username'] as String,
      userAvatar: (_currentUser!['avatar'] ?? '').toString(),
      imageUrl: MediaHelper.buildDataUri(
        bytes,
        mimeType: MediaHelper.guessMimeType(image.path),
      ),
      timestamp: DateTime.now(),
    );

    await StoryService.addStory(story);

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Story added to your feed.')),
    );
    await _loadData();
  }

  Future<void> _viewStoryGroup(List<Story> stories) async {
    if (stories.isEmpty) {
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoryViewScreen(
          stories: stories,
          initialStory: stories.first,
        ),
      ),
    );
    await _loadData();
  }

  void _viewProfile(String username) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(viewedUsername: username),
      ),
    ).then((_) => _loadData());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            : RefreshIndicator(
                onRefresh: _refreshFeed,
                color: const Color(0xFFFD1D1D),
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(child: _buildAppBar()),
                    SliverToBoxAdapter(child: _buildStoriesSection()),
                    if (_posts.isEmpty)
                      const SliverFillRemaining(
                        hasScrollBody: false,
                        child: _EmptyFeed(),
                      )
                    else
                      SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final post = _posts[index];
                            if (post.postType == 1 && post.imageUrl != null) {
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: InstagramPost(
                                  post: post,
                                  currentUsername:
                                      _currentUser?['username'] as String?,
                                  currentUserAvatar:
                                      _currentUser?['avatar'] as String?,
                                  isOnline: _onlineMap[post.username] ?? false,
                                  onProfileTap: () =>
                                      _viewProfile(post.username),
                                ),
                              );
                            }

                            if (post.videoUrl == null) {
                              return const SizedBox.shrink();
                            }

                            return Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: TikTokPost(
                                post: post,
                                currentUsername:
                                    _currentUser?['username'] as String?,
                                currentUserAvatar:
                                    _currentUser?['avatar'] as String?,
                                isOnline: _onlineMap[post.username] ?? false,
                                onProfileTap: () => _viewProfile(post.username),
                              ),
                            );
                          },
                          childCount: _posts.length,
                        ),
                      ),
                  ],
                ),
              ),
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  Widget _buildAppBar() {
    final greeting = _greetingLine;
    final displayName = _displayName;
    final timeLabel = _formatClock(_now);

    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$greeting, $displayName',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                timeLabel,
                style: const TextStyle(
                  color: Colors.grey,
                  fontSize: 12,
                ),
              ),
            ],
          ),
          const Spacer(),
          ShaderMask(
            shaderCallback: (bounds) => const LinearGradient(
              colors: [Color(0xFF833AB4), Color(0xFFFD1D1D), Color(0xFFF77737)],
            ).createShader(bounds),
            child: const Text(
              'SocialTok',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 18,
              ),
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const InboxScreen(
                    showNotificationsTab: true,
                    showMessagesTab: false,
                  ),
                ),
              );
              await _loadUnreadNotificationState();
            },
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(
                  Icons.favorite_border,
                  color: Colors.white,
                  size: 24,
                ),
                if (_hasUnreadNotifications)
                  const Positioned(
                    right: -1,
                    top: -1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: Color(0xFFFD1D1D),
                        shape: BoxShape.circle,
                      ),
                      child: SizedBox(width: 10, height: 10),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStoriesSection() {
    final currentUsername = (_currentUser?['username'] ?? '').toString();
    final groupedStories = <Story>[];
    final seenUsernames = <String>{currentUsername};

    for (final story in _stories) {
      if (seenUsernames.add(story.username)) {
        groupedStories.add(story);
      }
    }

    return Container(
      height: 100,
      color: Colors.black,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        itemCount: groupedStories.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return _buildYourStory();
          }

          final story = groupedStories[index - 1];
          return _buildStoryItem(story);
        },
      ),
    );
  }

  Widget _buildYourStory() {
    final currentUsername = (_currentUser?['username'] ?? '').toString();
    final ownStories =
        _stories.where((story) => story.username == currentUsername).toList();
    final avatarProvider =
        MediaHelper.imageProvider(_currentUser?['avatar'] as String?);

    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: GestureDetector(
        onTap:
            ownStories.isEmpty ? _addStory : () => _viewStoryGroup(ownStories),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.bottomRight,
              children: [
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.grey[900],
                    image: avatarProvider == null
                        ? null
                        : DecorationImage(
                            image: avatarProvider,
                            fit: BoxFit.cover,
                          ),
                  ),
                  child: avatarProvider == null
                      ? const Icon(Icons.person, color: Colors.white, size: 30)
                      : null,
                ),
                GestureDetector(
                  onTap: _addStory,
                  child: Container(
                    width: 20,
                    height: 20,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFFD1D1D),
                      border: Border.fromBorderSide(
                        BorderSide(color: Colors.black, width: 2),
                      ),
                    ),
                    child: const Icon(Icons.add, color: Colors.white, size: 14),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Your Story',
              style: TextStyle(color: Colors.white, fontSize: 10),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStoryItem(Story story) {
    final avatarProvider = MediaHelper.imageProvider(story.userAvatar);
    final groupedStories =
        _stories.where((item) => item.username == story.username).toList();

    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: GestureDetector(
        onTap: () => _viewStoryGroup(groupedStories),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(2.5),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: !story.viewed
                    ? const LinearGradient(
                        colors: [
                          Color(0xFF833AB4),
                          Color(0xFFFD1D1D),
                          Color(0xFFF77737),
                        ],
                      )
                    : null,
                border: story.viewed
                    ? Border.all(color: Colors.grey, width: 1)
                    : null,
              ),
              child: CircleAvatar(
                radius: 28,
                backgroundColor: Colors.grey[900],
                backgroundImage: avatarProvider,
                child: avatarProvider == null
                    ? const Icon(Icons.person, color: Colors.white)
                    : null,
              ),
            ),
            const SizedBox(height: 4),
            SizedBox(
              width: 60,
              child: Text(
                story.username,
                style: const TextStyle(color: Colors.white, fontSize: 10),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomNav() {
    return Container(
      height: 60,
      decoration: const BoxDecoration(
        color: Colors.black,
        border: Border(top: BorderSide(color: Colors.grey, width: 0.3)),
      ),
      child: BottomNavigationBar(
        backgroundColor: Colors.black,
        type: BottomNavigationBarType.fixed,
        currentIndex: 0,
        onTap: (index) {
          switch (index) {
            case 1:
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SearchScreen()),
              );
              break;
            case 2:
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const AddPostScreen()),
              ).then((_) => _refreshFeed());
              break;
            case 3:
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const InboxScreen(
                    showNotificationsTab: false,
                    showMessagesTab: true,
                  ),
                ),
              );
              break;
            case 4:
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              ).then((_) => _loadData());
              break;
          }
        },
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.grey,
        items: [
          const BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.search), label: 'Search'),
          const BottomNavigationBarItem(
              icon: Icon(Icons.add_box), label: 'Post'),
          BottomNavigationBarItem(
            icon: Stack(
              clipBehavior: Clip.none,
              children: [
                const Icon(Icons.mail_outline),
                if (_hasUnreadMessages)
                  Positioned(
                    right: -2,
                    top: -2,
                    child: Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: Color(0xFFFD1D1D),
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
            label: 'Inbox',
          ),
          const BottomNavigationBarItem(
              icon: Icon(Icons.person), label: 'Profile'),
        ],
      ),
    );
  }
}

class _EmptyFeed extends StatelessWidget {
  const _EmptyFeed();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.dynamic_feed_outlined, color: Colors.grey, size: 72),
            SizedBox(height: 16),
            Text(
              'No posts yet',
              style: TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            SizedBox(height: 8),
            Text(
              'Create a post to start filling your feed.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }
}
