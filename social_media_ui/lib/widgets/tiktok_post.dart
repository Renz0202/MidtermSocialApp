import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/post.dart';
import '../models/post_comment.dart';
import '../screens/profile_screen.dart';
import '../services/post_service.dart';
import '../utils/media_helper.dart';

class TikTokPost extends StatefulWidget {
  final Post post;
  final String? currentUsername;
  final String? currentUserAvatar;
  final bool isOnline;
  final VoidCallback? onProfileTap;

  const TikTokPost({
    super.key,
    required this.post,
    this.currentUsername,
    this.currentUserAvatar,
    this.isOnline = false,
    this.onProfileTap,
  });

  @override
  State<TikTokPost> createState() => _TikTokPostState();
}

class _TikTokPostState extends State<TikTokPost> {
  late final VideoPlayerController _controller;
  bool _isPlaying = false;
  bool _isInitialized = false;
  bool _hasVideoError = false;

  @override
  void initState() {
    super.initState();
    _controller = _buildController(widget.post.videoUrl ?? '');
    _controller.initialize().then((_) async {
      await _controller.setLooping(true);
      await _controller.play();

      if (!mounted) {
        return;
      }

      setState(() {
        _isInitialized = true;
        _isPlaying = true;
      });
    }).catchError((error) {
      if (!mounted) {
        return;
      }

      setState(() {
        _hasVideoError = true;
      });
      debugPrint('Video Error: $error');
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  VideoPlayerController _buildController(String source) {
    if (MediaHelper.isRemoteUrl(source)) {
      return VideoPlayerController.networkUrl(Uri.parse(source));
    }

    if (!kIsWeb) {
      return VideoPlayerController.file(File(source));
    }

    return VideoPlayerController.networkUrl(Uri.parse(source));
  }

  bool get _canReact =>
      (widget.currentUsername ?? '').trim().isNotEmpty &&
      (widget.post.id ?? '').trim().isNotEmpty;

  bool get _isLiked =>
      widget.currentUsername != null &&
      widget.post.likedBy.contains(widget.currentUsername);

  String get _displayUsername => widget.post.username;

  Future<void> _togglePlay() async {
    if (!_isInitialized) {
      return;
    }

    if (_isPlaying) {
      await _controller.pause();
    } else {
      await _controller.play();
    }

    if (!mounted) return;
    setState(() {
      _isPlaying = !_isPlaying;
    });
  }

  Future<void> _toggleLike() async {
    if (!_canReact) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Login to like videos.')),
      );
      return;
    }

    await PostService.toggleLike(
      postId: widget.post.id!,
      username: widget.currentUsername!.trim(),
    );
  }

  Future<void> _addComment(String text) async {
    final commentText = text.trim();
    if (commentText.isEmpty || !_canReact) {
      if (!_canReact) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Login to comment on videos.')),
        );
      }
      return;
    }

    final comment = PostComment(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      username: widget.currentUsername!.trim(),
      avatar: (widget.currentUserAvatar ??
              'https://i.pravatar.cc/150?u=${widget.currentUsername}')
          .toString(),
      text: commentText,
      timestamp: DateTime.now(),
    );

    await PostService.addComment(postId: widget.post.id!, comment: comment);
  }

  void _showComments() {
    if ((widget.post.id ?? '').isEmpty) return;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.black.withValues(alpha: 0.92),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StreamBuilder<Post?>(
        stream: PostService.streamPost(widget.post.id!),
        initialData: widget.post,
        builder: (context, snapshot) {
          final livePost = snapshot.data ?? widget.post;
          final comments = livePost.comments;
          final controller = TextEditingController();

          return Container(
            height: MediaQuery.of(context).size.height * 0.6,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${comments.length} Comments',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(color: Colors.white54),
                Expanded(
                  child: comments.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.chat_bubble_outline,
                                color: Colors.white54,
                                size: 50,
                              ),
                              SizedBox(height: 10),
                              Text(
                                'No comments yet.',
                                style: TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        )
                      : ListView.builder(
                          itemCount: comments.length,
                          itemBuilder: (context, index) {
                            final comment = comments[index];
                            return ListTile(
                              leading: CircleAvatar(
                                backgroundImage:
                                    NetworkImage(comment.avatar),
                              ),
                              title: RichText(
                                text: TextSpan(
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                  ),
                                  children: [
                                    TextSpan(
                                      text: '${comment.username} ',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    TextSpan(text: comment.text),
                                  ],
                                ),
                              ),
                              subtitle: Text(
                                _formatCommentTime(comment.timestamp),
                                style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 12,
                                ),
                              ),
                            );
                          },
                        ),
                ),
                Container(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: controller,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            hintText: 'Add a comment...',
                            hintStyle: TextStyle(color: Colors.grey),
                            enabledBorder: UnderlineInputBorder(
                              borderSide: BorderSide(color: Colors.white24),
                            ),
                            focusedBorder: UnderlineInputBorder(
                              borderSide: BorderSide(color: Colors.white),
                            ),
                          ),
                          onSubmitted: (value) {
                            _addComment(value);
                            controller.clear();
                          },
                        ),
                      ),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: IconButton(
                          icon: const Icon(Icons.send, color: Colors.white),
                          onPressed: () {
                            _addComment(controller.text);
                            controller.clear();
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  String _formatCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(1)}M';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1)}K';
    }
    return count.toString();
  }

  String _formatCommentTime(DateTime timestamp) {
    final difference = DateTime.now().difference(timestamp);
    if (difference.inMinutes < 1) return 'Just now';
    if (difference.inMinutes < 60) return '${difference.inMinutes}m';
    if (difference.inHours < 24) return '${difference.inHours}h';
    return '${difference.inDays}d';
  }

  void _openProfile() {
    final action = widget.onProfileTap;
    if (action != null) {
      action();
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(viewedUsername: widget.post.username),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final avatarProvider = MediaHelper.imageProvider(widget.post.userAvatar);
    final likeLabel = _formatCount(widget.post.likes);
    final commentLabel = _formatCount(widget.post.comments.length);

    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 400, maxHeight: 700),
      child: AspectRatio(
        aspectRatio: 9 / 16,
        child: Container(
          color: Colors.black,
          child: Stack(
            children: [
              Center(
                child: _hasVideoError
                    ? const _VideoErrorState()
                    : _isInitialized && _controller.value.isInitialized
                        ? VideoPlayer(_controller)
                        : const Center(
                            child: CircularProgressIndicator(
                              color: Color(0xFF00F2EA),
                            ),
                          ),
              ),
              Positioned.fill(
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _togglePlay,
                    child: Container(color: Colors.transparent),
                  ),
                ),
              ),
              if (_isInitialized && !_isPlaying)
                Center(
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.all(15),
                      decoration: const BoxDecoration(
                        color: Colors.black45,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow,
                        color: Colors.white,
                        size: 50,
                      ),
                    ),
                  ),
                ),
              Positioned(
                bottom: 15,
                left: 12,
                right: 60,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: _openProfile,
                        child: Text(
                          '@$_displayUsername',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            shadows: [
                              Shadow(color: Colors.black54, blurRadius: 4),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      widget.post.contentText,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        shadows: [
                          Shadow(color: Colors.black54, blurRadius: 4),
                        ],
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              Positioned(
                right: 8,
                bottom: 15,
                child: Column(
                  children: [
                    MouseRegion(
                      cursor: SystemMouseCursors.click,
                      child: GestureDetector(
                        onTap: _openProfile,
                        child: Stack(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: [
                                    Color(0xFF833AB4),
                                    Color(0xFFFD1D1D),
                                    Color(0xFFF77737),
                                  ],
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 20,
                                backgroundImage: avatarProvider,
                                child: avatarProvider == null
                                    ? const Icon(Icons.person)
                                    : null,
                              ),
                            ),
                            if (widget.isOnline)
                              Positioned(
                                right: 0,
                                bottom: 0,
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: Colors.greenAccent.shade400,
                                    shape: BoxShape.circle,
                                    border:
                                        Border.all(color: Colors.black, width: 1),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _buildSideIcon(
                      _isLiked ? Icons.favorite : Icons.favorite_border,
                      likeLabel,
                      _toggleLike,
                      color: _isLiked ? Colors.red : Colors.white,
                    ),
                    const SizedBox(height: 20),
                    _buildSideIcon(
                      Icons.comment,
                      commentLabel,
                      _showComments,
                    ),
                    const SizedBox(height: 20),
                    _buildSideIcon(Icons.share, 'Share', () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Video shared!')),
                      );
                    }),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSideIcon(
    IconData icon,
    String label,
    VoidCallback onTap, {
    Color color = Colors.white,
  }) {
    return Column(
      children: [
        MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            onTap: onTap,
            child: Icon(icon, color: color, size: 32),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _VideoErrorState extends StatelessWidget {
  const _VideoErrorState();

  @override
  Widget build(BuildContext context) {
    return const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.videocam_off, color: Colors.white70, size: 48),
        SizedBox(height: 12),
        Text(
          'This video could not be loaded.',
          style: TextStyle(color: Colors.white70),
        ),
      ],
    );
  }
}
