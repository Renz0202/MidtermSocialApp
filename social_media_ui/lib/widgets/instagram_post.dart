import 'package:flutter/material.dart';

import '../models/post.dart';
import '../models/post_comment.dart';
import '../screens/profile_screen.dart';
import '../services/notification_service.dart';
import '../services/post_service.dart';
import '../utils/media_helper.dart';

class InstagramPost extends StatefulWidget {
  final Post post;
  final String? currentUsername;
  final String? currentUserAvatar;
  final bool isOnline;
  final VoidCallback? onProfileTap;

  const InstagramPost({
    super.key,
    required this.post,
    this.currentUsername,
    this.currentUserAvatar,
    this.isOnline = false,
    this.onProfileTap,
  });

  @override
  State<InstagramPost> createState() => _InstagramPostState();
}

class _InstagramPostState extends State<InstagramPost> {
  final TextEditingController _commentController = TextEditingController();
  bool _heartFlash = false;
  late Post _livePost;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  bool get _canReact =>
      (widget.currentUsername ?? '').trim().isNotEmpty &&
      (_livePost.id ?? '').trim().isNotEmpty;

  @override
  void initState() {
    super.initState();
    _livePost = widget.post;
  }

  @override
  void didUpdateWidget(covariant InstagramPost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id ||
        oldWidget.post.likes != widget.post.likes ||
        oldWidget.post.likedBy != widget.post.likedBy ||
        oldWidget.post.comments.length != widget.post.comments.length) {
      _livePost = widget.post;
    }
  }

  bool get _isLiked =>
      (widget.currentUsername != null &&
          _livePost.likedBy.contains(widget.currentUsername));

  Future<void> _toggleLike() async {
    if (!_canReact) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Login to like posts.')),
      );
      return;
    }

    final liker = widget.currentUsername!.trim();
    final alreadyLiked = _isLiked;

    setState(() {
      _heartFlash = !alreadyLiked; // Flash only on like, not unlike.
      final likedBy = List<String>.from(_livePost.likedBy);
      if (alreadyLiked) {
        likedBy.remove(liker);
      } else {
        likedBy.add(liker);
      }
      final nextLikes = (_livePost.likes + (alreadyLiked ? -1 : 1)).clamp(0, 1 << 31);
      _livePost = Post(
        id: _livePost.id,
        username: _livePost.username,
        userAvatar: _livePost.userAvatar,
        contentText: _livePost.contentText,
        imageUrl: _livePost.imageUrl,
        videoUrl: _livePost.videoUrl,
        postType: _livePost.postType,
        timestamp: _livePost.timestamp,
        likes: nextLikes.toInt(),
        likedBy: likedBy,
        comments: _livePost.comments,
      );
    });

    await PostService.toggleLike(
      postId: _livePost.id!,
      username: liker,
    );
    if (!alreadyLiked) {
      await NotificationService.addPostLikeNotification(
        toUsername: _livePost.username,
        fromUsername: liker,
        fromAvatar: (widget.currentUserAvatar ??
                'https://i.pravatar.cc/150?u=${widget.currentUsername}')
            .toString(),
        postId: _livePost.id ?? '',
      );
    }

    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (mounted) {
      setState(() => _heartFlash = false);
    }
  }

  Future<void> _addComment() async {
    final text = _commentController.text.trim();
    if (text.isEmpty) {
      return;
    }
    if (!_canReact) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Login to comment on posts.')),
      );
      return;
    }

    final comment = PostComment(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      username: widget.currentUsername!.trim(),
      avatar: (widget.currentUserAvatar ??
              'https://i.pravatar.cc/150?u=${widget.currentUsername}')
          .toString(),
      text: text,
      timestamp: DateTime.now(),
    );

    _commentController.clear();
    await PostService.addComment(postId: _livePost.id!, comment: comment);
  }

  void _showComments() {
    if ((_livePost.id ?? '').isEmpty) {
      return;
    }

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => StreamBuilder<Post?>(
        stream: PostService.streamPost(_livePost.id!),
        initialData: _livePost,
        builder: (context, snapshot) {
          final livePost = snapshot.data ?? _livePost;
          final comments = livePost.comments;

          return DraggableScrollableSheet(
            initialChildSize: 0.65,
            minChildSize: 0.5,
            maxChildSize: 0.9,
            expand: false,
            builder: (context, scrollController) => Column(
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[300],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(
                    '${comments.length} Comments',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: comments.isEmpty
                      ? const Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.chat_bubble_outline,
                                size: 50,
                                color: Colors.grey,
                              ),
                              SizedBox(height: 10),
                              Text('No comments yet. Be the first!'),
                            ],
                          ),
                        )
                      : ListView.builder(
                          controller: scrollController,
                          itemCount: comments.length,
                          itemBuilder: (context, index) {
                            final comment = comments[index];
                            return ListTile(
                              leading: CircleAvatar(
                                radius: 18,
                                backgroundImage:
                                    NetworkImage(comment.avatar),
                              ),
                              title: RichText(
                                text: TextSpan(
                                  style: const TextStyle(
                                    color: Colors.black,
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
                                  color: Colors.grey,
                                  fontSize: 12,
                                ),
                              ),
                            );
                          },
                        ),
                ),
                Padding(
                  padding: EdgeInsets.only(
                    bottom: MediaQuery.of(context).viewInsets.bottom + 10,
                    left: 10,
                    right: 10,
                    top: 10,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundImage: NetworkImage(
                          (widget.currentUserAvatar ??
                                  'https://i.pravatar.cc/150?img=10')
                              .toString(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 15),
                          decoration: BoxDecoration(
                            color: Colors.grey[100],
                            borderRadius: BorderRadius.circular(25),
                          ),
                          child: TextField(
                            controller: _commentController,
                            decoration: const InputDecoration(
                              hintText: 'Add a comment...',
                              border: InputBorder.none,
                            ),
                            onSubmitted: (_) => _addComment(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          onTap: _addComment,
                          child: const Text(
                            'Post',
                            style: TextStyle(
                              color: Colors.blue,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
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
    final screenWidth = MediaQuery.of(context).size.width;
    final avatarProvider = MediaHelper.imageProvider(widget.post.userAvatar);
    final likeCount = _livePost.likes;
    final commentCount = _livePost.comments.length;

    return Container(
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _openProfile,
                    child: Stack(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundImage: avatarProvider,
                          child: avatarProvider == null
                              ? const Icon(Icons.person, size: 16)
                              : null,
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
                                border: Border.all(color: Colors.white, width: 1),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: _openProfile,
                      child: Text(
                        widget.post.username,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
                const Icon(Icons.more_horiz, size: 18),
              ],
            ),
          ),
          MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              onDoubleTap: _toggleLike,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  MediaHelper.buildImage(
                    widget.post.imageUrl ?? '',
                    width: screenWidth,
                    height: screenWidth,
                    fit: BoxFit.cover,
                  ),
                  if (_heartFlash)
                    TweenAnimationBuilder<double>(
                      tween: Tween<double>(begin: 0, end: 1),
                      duration: const Duration(milliseconds: 250),
                      builder: (context, value, child) => Transform.scale(
                        scale: value,
                        child: const Icon(
                          Icons.favorite,
                          color: Colors.white,
                          size: 80,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Row(
              children: [
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _toggleLike,
                    child: Icon(
                      _isLiked ? Icons.favorite : Icons.favorite_border,
                      color: _isLiked ? Colors.red : Colors.black,
                      size: 26,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: _showComments,
                    child: const Icon(Icons.chat_bubble_outline, size: 26),
                  ),
                ),
                const SizedBox(width: 12),
                MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Post shared!')),
                      );
                    },
                    child: const Icon(Icons.share_outlined, size: 26),
                  ),
                ),
                const Spacer(),
                const MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Icon(Icons.bookmark_border, size: 26),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 4),
            child: Text(
              '$likeCount likes',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, right: 12, bottom: 8),
            child: RichText(
              text: TextSpan(
                style: const TextStyle(color: Colors.black, fontSize: 13),
                children: [
                  TextSpan(
                    text: '${widget.post.username} ',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  TextSpan(text: widget.post.contentText),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(left: 12, bottom: 10),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: _showComments,
                child: Text(
                  commentCount == 0
                      ? 'Add a comment...'
                      : 'View all $commentCount comments',
                  style: TextStyle(color: Colors.grey[600], fontSize: 13),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
