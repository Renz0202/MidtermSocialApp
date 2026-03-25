import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/story.dart';
import '../services/message_service.dart';
import '../services/notification_service.dart';
import '../services/story_service.dart';
import '../services/user_service.dart';
import '../utils/media_helper.dart';
import 'chat_screen.dart';
import 'profile_screen.dart';

class StoryViewScreen extends StatefulWidget {
  final List<Story> stories;
  final Story initialStory;

  const StoryViewScreen({
    super.key,
    required this.stories,
    required this.initialStory,
  });

  @override
  State<StoryViewScreen> createState() => _StoryViewScreenState();
}

class _StoryViewScreenState extends State<StoryViewScreen> {
  static const int _storyDurationMs = 5000;
  static const Duration _tick = Duration(milliseconds: 100);

  late final PageController _pageController;
  final TextEditingController _commentController = TextEditingController();
  final FocusNode _commentFocusNode = FocusNode();
  Timer? _timer;
  int _currentIndex = 0;
  double _progress = 0;
  bool _isPaused = false;
  bool _isResolvingCurrentUser = true;
  String? _currentUsername;
  String? _currentUserAvatar;
  final Set<String> _highlightedStoryIds = <String>{};
  final Set<String> _likedStoryIds = <String>{};

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.stories.indexWhere(
      (story) => story.id == widget.initialStory.id,
    );
    if (_currentIndex < 0) {
      _currentIndex = 0;
    }
    _highlightedStoryIds.addAll(
      widget.stories
          .where((story) => story.isHighlighted)
          .map((story) => story.id),
    );
    _pageController = PageController(initialPage: _currentIndex);
    _markCurrentStoryViewed();
    _startProgress();
    _commentFocusNode.addListener(_handleCommentFocusChange);
    _loadCurrentUser();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _commentController.dispose();
    _commentFocusNode
      ..removeListener(_handleCommentFocusChange)
      ..dispose();
    _pageController.dispose();
    super.dispose();
  }

  void _handleCommentFocusChange() {
    if (!mounted) {
      return;
    }

    setState(() {
      _isPaused = _commentFocusNode.hasFocus;
    });

    if (!_commentFocusNode.hasFocus) {
      _startProgress();
    }
  }

  Future<void> _loadCurrentUser() async {
    final currentUser = await UserService.getCurrentUser();
    if (!mounted) {
      return;
    }

    setState(() {
      _currentUsername = (currentUser?['username'] ?? '').toString();
      _currentUserAvatar = (currentUser?['avatar'] ?? '').toString();
      _isResolvingCurrentUser = false;
    });
  }

  void _startProgress() {
    _timer?.cancel();
    _timer = Timer.periodic(_tick, (timer) {
      if (_isPaused || !mounted) {
        return;
      }

      setState(() {
        _progress += _tick.inMilliseconds / _storyDurationMs;
      });

      if (_progress >= 1) {
        _nextStory();
      }
    });
  }

  void _markCurrentStoryViewed() {
    StoryService.markViewed(widget.stories[_currentIndex].id);
  }

  void _nextStory() {
    if (_currentIndex < widget.stories.length - 1) {
      setState(() {
        _currentIndex++;
        _progress = 0;
      });
      _markCurrentStoryViewed();
      _pageController.animateToPage(
        _currentIndex,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      _startProgress();
    } else {
      Navigator.pop(context);
    }
  }

  void _previousStory() {
    if (_currentIndex > 0) {
      setState(() {
        _currentIndex--;
        _progress = 0;
      });
      _markCurrentStoryViewed();
      _pageController.animateToPage(
        _currentIndex,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      _startProgress();
    }
  }

  void _toggleLike() async {
    final story = widget.stories[_currentIndex];
    final storyId = story.id;
    final currentUsername = (_currentUsername ?? '').trim();
    final isOwnStory = currentUsername.isNotEmpty && currentUsername == story.username;
    final wasLiked = _likedStoryIds.contains(storyId);

    setState(() {
      if (wasLiked) {
        _likedStoryIds.remove(storyId);
      } else {
        _likedStoryIds.add(storyId);
      }
    });

    if (isOwnStory || currentUsername.isEmpty) {
      return;
    }

    if (wasLiked) {
      await NotificationService.removeStoryLikeNotification(
        toUsername: story.username,
        fromUsername: currentUsername,
        storyId: storyId,
      );
    } else {
      await NotificationService.addStoryLikeNotification(
        toUsername: story.username,
        fromUsername: currentUsername,
        fromAvatar: (_currentUserAvatar ?? '').toString(),
        storyId: storyId,
      );
    }
  }

  Future<void> _shareStory() async {
    final story = widget.stories[_currentIndex];
    await Clipboard.setData(
      ClipboardData(text: 'socialtok://story/${story.id}'),
    );

    if (!mounted) {
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
          content: Text('Story from ${story.username} copied to clipboard')),
    );
  }

  Future<void> _sendMessageToStoryOwner() async {
    final message = _commentController.text.trim();
    if (message.isEmpty) {
      return;
    }

    final story = widget.stories[_currentIndex];
    _commentController.clear();
    _commentFocusNode.unfocus();

    await MessageService.sendMessage(
      username: story.username,
      avatarUrl: story.userAvatar,
      text: message,
    );

    if (!mounted) {
      return;
    }

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          username: story.username,
          avatarUrl: story.userAvatar,
        ),
      ),
    );
  }

  Future<void> _addStoryToHighlights() async {
    final story = widget.stories[_currentIndex];
    await StoryService.updateHighlightStatus(
      storyId: story.id,
      isHighlighted: true,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _highlightedStoryIds.add(story.id);
      widget.stories[_currentIndex] = story.copyWith(isHighlighted: true);
    });

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Story added to highlights')),
    );

    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ProfileScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentStory = widget.stories[_currentIndex];
    final isLiked = _likedStoryIds.contains(currentStory.id);
    final isHighlighted = _highlightedStoryIds.contains(currentStory.id);
    final isOwnStory =
        !_isResolvingCurrentUser &&
        _currentUsername != null &&
        _currentUsername == currentStory.username;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            onPageChanged: (index) {
              setState(() {
                _currentIndex = index;
                _progress = 0;
              });
              _markCurrentStoryViewed();
              _startProgress();
            },
            itemCount: widget.stories.length,
            itemBuilder: (context, index) {
              final story = widget.stories[index];
              final avatarProvider =
                  MediaHelper.imageProvider(story.userAvatar);

              return GestureDetector(
                onTapDown: (details) {
                  final width = MediaQuery.of(context).size.width;
                  if (details.localPosition.dx < width / 2) {
                    _previousStory();
                  } else {
                    _nextStory();
                  }
                },
                onLongPress: () {
                  setState(() => _isPaused = true);
                },
                onLongPressUp: () {
                  setState(() => _isPaused = false);
                  _startProgress();
                },
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    MediaHelper.buildImage(
                      story.imageUrl,
                      fit: BoxFit.cover,
                      errorWidget: Container(
                        color: Colors.grey[900],
                        child: const Center(
                          child: Icon(
                            Icons.image_not_supported,
                            color: Colors.white70,
                            size: 48,
                          ),
                        ),
                      ),
                    ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.black.withValues(alpha: 0.55),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 40,
                      left: 10,
                      right: 10,
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 16,
                            backgroundImage: avatarProvider,
                            child: avatarProvider == null
                                ? const Icon(
                                    Icons.person,
                                    color: Colors.white,
                                    size: 16,
                                  )
                                : null,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            story.username,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _getTimeAgo(story.timestamp),
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(Icons.close, color: Colors.white),
                            onPressed: () => Navigator.pop(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          Positioned(
            top: 20,
            left: 10,
            right: 10,
            child: Row(
              children: List.generate(widget.stories.length, (index) {
                return Expanded(
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    height: 2,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: index < _currentIndex
                          ? 1
                          : index == _currentIndex
                              ? _progress.clamp(0.0, 1.0).toDouble()
                              : 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: SafeArea(
              top: false,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  if (!isOwnStory && !_isResolvingCurrentUser) ...[
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.2),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _commentController,
                                focusNode: _commentFocusNode,
                                style: const TextStyle(color: Colors.white),
                                textInputAction: TextInputAction.send,
                                onSubmitted: (_) => _sendMessageToStoryOwner(),
                                decoration: const InputDecoration(
                                  hintText: 'Send a message...',
                                  hintStyle: TextStyle(color: Colors.white70),
                                  border: InputBorder.none,
                                ),
                              ),
                            ),
                            IconButton(
                              onPressed: _sendMessageToStoryOwner,
                              icon: const Icon(
                                Icons.send_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ] else
                    const Spacer(),
                  _StoryActionButton(
                    icon: isLiked ? Icons.favorite : Icons.favorite_border,
                    onTap: _toggleLike,
                    backgroundColor: isLiked
                        ? Colors.red
                        : Colors.white.withValues(alpha: 0.14),
                    iconColor: Colors.white,
                  ),
                  if (isOwnStory) ...[
                    const SizedBox(width: 10),
                    _StoryActionButton(
                      icon: isHighlighted
                          ? Icons.bookmark
                          : Icons.bookmark_border,
                      onTap: _addStoryToHighlights,
                      backgroundColor: isHighlighted
                          ? Colors.amber
                          : Colors.white.withValues(alpha: 0.14),
                      iconColor: isHighlighted ? Colors.black : Colors.white,
                    ),
                  ],
                  const SizedBox(width: 10),
                  _StoryActionButton(
                    icon: Icons.share_outlined,
                    onTap: _shareStory,
                    backgroundColor: Colors.white.withValues(alpha: 0.14),
                    iconColor: Colors.white,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _getTimeAgo(DateTime timestamp) {
    final difference = DateTime.now().difference(timestamp);

    if (difference.inMinutes < 1) {
      return 'Just now';
    }
    if (difference.inMinutes < 60) {
      return '${difference.inMinutes}m ago';
    }
    if (difference.inHours < 24) {
      return '${difference.inHours}h ago';
    }
    return '${difference.inDays}d ago';
  }
}

class _StoryActionButton extends StatelessWidget {
  const _StoryActionButton({
    required this.icon,
    required this.onTap,
    required this.backgroundColor,
    required this.iconColor,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color backgroundColor;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: backgroundColor,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: IconButton(
        onPressed: onTap,
        icon: Icon(icon, color: iconColor),
      ),
    );
  }
}
