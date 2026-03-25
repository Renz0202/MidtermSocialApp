import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/post.dart';
import '../models/story.dart';
import '../services/post_service.dart';
import '../services/story_service.dart';
import '../services/user_service.dart';
import '../utils/media_helper.dart';
import 'edit_profile_screen.dart';
import 'login_screen.dart';
import 'story_view_screen.dart';
import 'chat_screen.dart';
import 'user_list_dialog.dart';

class ProfileScreen extends StatefulWidget {
  final String? viewedUsername;

  const ProfileScreen({super.key, this.viewedUsername});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  final ImagePicker _picker = ImagePicker();
  late TabController _tabController;

  Map<String, dynamic>? _profileUser;
  List<Post> _userPosts = [];
  List<Story> _highlightStories = [];
  StreamSubscription<List<Post>>? _postsSubscription;
  bool _isFollowing = false;
  bool _hasRequested = false;
  bool _isOwnProfile = true;
  bool _isLoading = true;
  bool get _profileOnline => UserService.isUserOnline(_profileUser);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _isOwnProfile = widget.viewedUsername == null;
    _loadProfileData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _postsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadProfileData() async {
    if (mounted) {
      setState(() => _isLoading = true);
    }

    final currentUser = await UserService.getCurrentUser();
    final profileUser = _isOwnProfile
        ? currentUser
        : await UserService.findUserByUsername(widget.viewedUsername!);

    // If no user is found and this is the viewer's own profile, send them back to login.
    if (_isOwnProfile && profileUser == null) {
      if (mounted) {
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginScreen()),
          (_) => false,
        );
      }
      return;
    }

    final resolvedProfile = profileUser ??
        <String, dynamic>{
          'username': widget.viewedUsername ?? 'user',
          'displayName': widget.viewedUsername ?? 'user',
          'email': '${widget.viewedUsername ?? 'user'}@socialtok.dev',
          'avatar':
              'https://i.pravatar.cc/150?u=${widget.viewedUsername ?? 'user'}',
          'bio': 'SocialTok User',
          'followers': <String>[],
          'following': <String>[],
        };
    final profileUsername = (resolvedProfile['username'] ?? '').toString();
    final userPosts =
        await PostService.getPostsByUsername(profileUsername);
    final userStories = (await StoryService.getStories())
        .where(
          (story) =>
              story.username ==
                  (resolvedProfile['username'] ?? '').toString() &&
              story.isHighlighted,
        )
        .toList();

    if (!mounted) {
      return;
    }

    _listenToPosts(profileUsername);

    setState(() {
      _profileUser = resolvedProfile;
      _userPosts = userPosts;
      _highlightStories = userStories;
      _isFollowing = !_isOwnProfile &&
          List<String>.from(currentUser?['following'] ?? const <String>[])
              .contains(resolvedProfile['username']);
      _hasRequested = !_isOwnProfile &&
          List<String>.from(currentUser?['followRequestsSent'] ?? const <String>[])
              .contains(resolvedProfile['username']);
      _isLoading = false;
    });
  }

  void _listenToPosts(String username) {
    _postsSubscription?.cancel();
    _postsSubscription =
        PostService.streamPostsByUsername(username).listen((posts) {
      if (!mounted) return;
      setState(() {
        _userPosts = posts;
      });
    });
  }

  Future<void> _pickAndSaveImage() async {
    if (!_isOwnProfile || _profileUser == null) {
      return;
    }

    final pickedFile = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 256,
      maxHeight: 256,
      imageQuality: 70,
    );
    if (pickedFile == null) {
      return;
    }

    try {
      final bytes = await pickedFile.readAsBytes();
      final avatar = MediaHelper.buildDataUri(
        bytes,
        mimeType: MediaHelper.guessMimeType(pickedFile.path),
      );

      await _syncUserIdentityUpdates(avatarOverride: avatar);

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile picture updated!')),
      );
      await _loadProfileData();
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to save image')),
      );
    }
  }

  void _editProfile() {
    if (!_isOwnProfile || _profileUser == null) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          currentName: (_profileUser!['displayName'] ?? '').toString(),
          currentUsername: (_profileUser!['username'] ?? '').toString(),
          currentPronouns: (_profileUser!['pronouns'] ?? '').toString(),
          currentBio: (_profileUser!['bio'] ?? '').toString(),
          currentAvatar: (_profileUser!['avatar'] ?? '').toString(),
          onSave: (_, __, ___, ____) {},
        ),
      ),
    ).then((_) => _loadProfileData());
  }

  Future<void> _shareProfile() async {
    final username = (_profileUser?['username'] ?? 'user').toString();
    await Clipboard.setData(
      ClipboardData(text: 'socialtok://profile/$username'),
    );

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profile link copied to clipboard!')),
    );
  }

  Future<void> _toggleFollow() async {
    if (_profileUser == null) {
      return;
    }

    final username = (_profileUser!['username'] ?? '').toString();
    try {
      if (_isFollowing) {
        await UserService.unfollow(username);
        await _loadProfileData();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unfollowed $username')),
        );
        return;
      }

      if (_hasRequested) {
        await UserService.cancelFollowRequest(username);
        await _loadProfileData();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Follow request canceled')),
        );
        return;
      }

      await UserService.sendFollowRequest(username);
      await _loadProfileData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Follow request sent to $username')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Sign in first to follow users.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _openChat() async {
    final username = (_profileUser?['username'] ?? '').toString();
    if (username.isEmpty) return;

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          username: username,
          avatarUrl: (_profileUser?['avatar'] ?? '').toString(),
        ),
      ),
    );
  }

  Future<void> _logout() async {
    await UserService.logout();
    if (!mounted) {
      return;
    }

    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Future<void> _syncUserIdentityUpdates({
    String? avatarOverride,
  }) async {
    if (_profileUser == null) {
      return;
    }

    final oldUsername = (_profileUser!['username'] ?? '').toString();
    final email = (_profileUser!['email'] ?? '').toString();
    final avatar = avatarOverride ??
        (_profileUser!['avatar'] ?? 'https://i.pravatar.cc/150?u=$oldUsername')
            .toString();

    final updatedUser = await UserService.updateProfile(
      email: email,
      avatar: avatar,
    );

    await PostService.updateUserDetails(
      oldUsername: oldUsername,
      newUsername: (updatedUser['username'] ?? oldUsername).toString(),
      avatar: (updatedUser['avatar'] ?? avatar).toString(),
    );
    await StoryService.updateUserDetails(
      oldUsername: oldUsername,
      newUsername: (updatedUser['username'] ?? oldUsername).toString(),
      avatar: (updatedUser['avatar'] ?? avatar).toString(),
    );
  }

  Future<void> _viewHighlightStory(Story story) async {
    if (_highlightStories.isEmpty) {
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => StoryViewScreen(
          stories: _highlightStories,
          initialStory: story,
        ),
      ),
    );

    await _loadProfileData();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final profileUser = _profileUser!;
    final followers = List<String>.from(profileUser['followers'] ?? const []);
    final following = List<String>.from(profileUser['following'] ?? const []);
    final avatarProvider =
        MediaHelper.imageProvider(profileUser['avatar'] as String?);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          (profileUser['username'] ?? 'Profile').toString(),
          style: const TextStyle(
            color: Colors.black,
            fontWeight: FontWeight.bold,
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          if (_isOwnProfile)
            IconButton(
              icon: const Icon(Icons.logout, color: Colors.black),
              onPressed: _logout,
            ),
        ],
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      MouseRegion(
                        cursor: _isOwnProfile
                            ? SystemMouseCursors.click
                            : SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _isOwnProfile
                              ? _pickAndSaveImage
                              : () {
                                  if (avatarProvider != null) {
                                    showDialog(
                                      context: context,
                                      builder: (context) => Dialog(
                                        backgroundColor: Colors.transparent,
                                        child: GestureDetector(
                                          onTap: () =>
                                              Navigator.of(context).pop(),
                                          child: InteractiveViewer(
                                            child: ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(16),
                                              child: Image(
                                                image: avatarProvider,
                                                fit: BoxFit.contain,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                },
                          child: Stack(
                            children: [
                              CircleAvatar(
                                radius: 50,
                                backgroundColor: Colors.grey[200],
                                backgroundImage: avatarProvider,
                                child: avatarProvider == null
                                    ? const Icon(
                                        Icons.person,
                                        color: Colors.black54,
                                        size: 36,
                                      )
                                    : null,
                              ),
                              if (_profileOnline)
                                Positioned(
                                  right: 4,
                                  bottom: 4,
                                  child: Container(
                                    width: 14,
                                    height: 14,
                                    decoration: BoxDecoration(
                                      color: Colors.greenAccent.shade400,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2,
                                      ),
                                    ),
                                  ),
                                ),
                              if (_isOwnProfile)
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFFD1D1D),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt,
                                      color: Colors.white,
                                      size: 16,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            _buildStat(_userPosts.length.toString(), 'Posts'),
                            GestureDetector(
                              onTap: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => UserListDialog(
                                    title: 'Followers',
                                    users: followers,
                                  ),
                                );
                              },
                              child: _buildStat(
                                followers.length.toString(),
                                'Followers',
                              ),
                            ),
                            GestureDetector(
                              onTap: () {
                                showDialog(
                                  context: context,
                                  builder: (_) => UserListDialog(
                                    title: 'Following',
                                    users: following,
                                  ),
                                );
                              },
                              child: _buildStat(
                                following.length.toString(),
                                'Following',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        (profileUser['displayName'] ?? profileUser['username'])
                            .toString(),
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        (profileUser['bio'] ?? '').toString(),
                        style: TextStyle(color: Colors.grey[600]),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildActionButton(
                          _isOwnProfile
                              ? 'Edit Profile'
                              : (_isFollowing
                                  ? 'Following'
                                  : (_hasRequested ? 'Requested' : 'Follow')),
                          _isOwnProfile ? _editProfile : _toggleFollow,
                          isPrimary: !_isOwnProfile && !_isFollowing,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildActionButton(
                          _isOwnProfile ? 'Share Profile' : 'Message',
                          _isOwnProfile ? _shareProfile : _openChat,
                          isPrimary: !_isOwnProfile,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_highlightStories.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  _buildStoryHighlights(),
                ],
                const Divider(),
              ],
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _SliverAppBarDelegate(
              TabBar(
                controller: _tabController,
                tabs: const [
                  Tab(icon: Icon(Icons.grid_on)),
                  Tab(icon: Icon(Icons.person_pin_outlined)),
                ],
                labelColor: Colors.black,
                unselectedLabelColor: Colors.grey,
                indicatorColor: Colors.black,
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            _buildPostGrid(),
            const Center(child: Text('Tagged posts appear here')),
          ],
        ),
      ),
    );
  }

  Widget _buildStat(String count, String label) {
    return Column(
      children: [
        Text(
          count,
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        Text(label, style: TextStyle(color: Colors.grey[600])),
      ],
    );
  }

  Widget _buildActionButton(
    String text,
    VoidCallback onTap, {
    bool isPrimary = true,
  }) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor:
              isPrimary ? const Color(0xFFFD1D1D) : Colors.grey[200],
          foregroundColor: isPrimary ? Colors.white : Colors.black,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildStoryHighlights() {
    final previewStory = _highlightStories.first;
    final imageProvider = MediaHelper.imageProvider(previewStory.imageUrl);

    return SizedBox(
      height: 100,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              onTap: () => _viewHighlightStory(previewStory),
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: Colors.grey[200],
                    backgroundImage: imageProvider,
                    child: imageProvider == null
                        ? const Icon(
                            Icons.image,
                            color: Colors.black54,
                          )
                        : null,
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Highlights',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _openPostDetail(Post post) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.black,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (context) {
        final imageProvider = MediaHelper.imageProvider(post.imageUrl);
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom + 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.symmetric(vertical: 12),
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.white24,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  if (post.postType == 1 && imageProvider != null)
                    AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image(
                          image: imageProvider,
                          fit: BoxFit.cover,
                        ),
                      ),
                    )
                  else
                    Container(
                      height: 220,
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: Colors.grey[900],
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.play_circle_fill,
                                color: Colors.white, size: 48),
                            SizedBox(height: 8),
                            Text(
                              'Video post',
                              style: TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      post.contentText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPostGrid() {
    if (_userPosts.isEmpty) {
      return const Center(
        child: Text(
          'No posts yet',
          style: TextStyle(color: Colors.grey),
        ),
      );
    }

    return GridView.builder(
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 2,
        mainAxisSpacing: 2,
      ),
      itemCount: _userPosts.length,
      itemBuilder: (context, index) {
        final post = _userPosts[index];
        final imageProvider = MediaHelper.imageProvider(post.imageUrl);

        return GestureDetector(
          onTap: () => _openPostDetail(post),
          child: post.postType == 1 && imageProvider != null
              ? Image(
                  image: imageProvider,
                  fit: BoxFit.cover,
                )
              : Container(
                  color: Colors.black,
                  child: const Center(
                    child: Icon(
                      Icons.play_circle_fill,
                      color: Colors.white,
                      size: 32,
                    ),
                  ),
                ),
        );
      },
    );
  }
}

class _SliverAppBarDelegate extends SliverPersistentHeaderDelegate {
  _SliverAppBarDelegate(this._tabBar);

  final TabBar _tabBar;

  @override
  double get minExtent => _tabBar.preferredSize.height;

  @override
  double get maxExtent => _tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: Colors.white,
      child: _tabBar,
    );
  }

  @override
  bool shouldRebuild(_SliverAppBarDelegate oldDelegate) => false;
}
