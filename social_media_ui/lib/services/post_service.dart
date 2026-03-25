import 'dart:io';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/post.dart';
import '../models/post_comment.dart';
import 'notification_service.dart';
import 'user_service.dart';

class PostService {
  static final _postsRef = FirebaseFirestore.instance.collection('posts');
  static final _storageRef = FirebaseStorage.instance.ref().child('post_media');
  static const String _localPostsKey = 'local_posts';

  static Future<void> _ensureSignedIn() async {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser != null) return;
    await auth.signInAnonymously();
  }

  static Future<List<Post>> getAllPosts() async {
    try {
      final querySnapshot =
          await _postsRef.orderBy('timestamp', descending: true).get();
      return querySnapshot.docs
          .map(
            (doc) => Post.fromMap({
              ...doc.data(),
              'id': doc.id,
            }),
          )
          .toList();
    } on FirebaseException {
      // Fallback to local cache if Firestore is unavailable or permission-denied.
      return _loadLocalPosts();
    } catch (_) {
      return _loadLocalPosts();
    }
  }

  static Future<String?> uploadMedia(File file,
      {required String postId}) async {
    await _ensureSignedIn();
    final ext = file.path.split('.').last;
    final ref = _storageRef.child('$postId.${ext}');
    final uploadTask = await ref.putFile(file);
    return await uploadTask.ref.getDownloadURL();
  }

  static Future<void> addPost(Post post,
      {File? imageFile, File? videoFile}) async {
    await _ensureSignedIn();
    String? imageUrl = post.imageUrl;
    String? videoUrl = post.videoUrl;
    final postId = _postsRef.doc().id;

    if (imageFile != null) {
      imageUrl = await uploadMedia(imageFile, postId: postId);
    }
    if (videoFile != null) {
      videoUrl = await uploadMedia(videoFile, postId: postId);
    }

    final postData = post.toMap();
    postData['imageUrl'] = imageUrl;
    postData['videoUrl'] = videoUrl;
    postData['timestamp'] = FieldValue.serverTimestamp();
    postData['likes'] = 0;
    postData['likedBy'] = <String>[];
    postData['comments'] = <Map<String, dynamic>>[];
    postData['id'] = postId;

    try {
      await _postsRef.doc(postId).set(postData);
      await _notifyFollowers(
        postId: postId,
        authorUsername: post.username,
        authorAvatar: (post.userAvatar).toString(),
      );
    } on FirebaseException {
      // Fallback: store locally if Firestore write fails.
      final localPost = Post(
        id: postId,
        username: post.username,
        userAvatar: post.userAvatar,
        contentText: post.contentText,
        imageUrl: imageUrl,
        videoUrl: videoUrl,
        postType: post.postType,
        timestamp: DateTime.now(),
        likes: 0,
        likedBy: const [],
        comments: const [],
      );
      await _saveLocalPost(localPost);
      await _notifyFollowers(
        postId: postId,
        authorUsername: post.username,
        authorAvatar: (post.userAvatar).toString(),
      );
    }
  }

  static Future<List<Post>> getPostsByUsername(String username) async {
    try {
      final querySnapshot = await _postsRef
          .where('username', isEqualTo: username)
          .orderBy('timestamp', descending: true)
          .get();
      return querySnapshot.docs
          .map(
            (doc) => Post.fromMap({
              ...doc.data(),
              'id': doc.id,
            }),
          )
          .toList();
    } on FirebaseException {
      final all = await _loadLocalPosts();
      return all.where((p) => p.username == username).toList();
    } catch (_) {
      final all = await _loadLocalPosts();
      return all.where((p) => p.username == username).toList();
    }
  }

  static Future<void> updateUserDetails({
    required String oldUsername,
    required String newUsername,
    required String avatar,
  }) async {
    try {
      final batch = FirebaseFirestore.instance.batch();
      final querySnapshot =
          await _postsRef.where('username', isEqualTo: oldUsername).get();
      for (final doc in querySnapshot.docs) {
        batch.update(doc.reference, {
          'username': newUsername,
          'userAvatar': avatar,
        });
      }
      await batch.commit();
    } catch (_) {
      // ignore firestore failures; update local cache instead
    }

    final localPosts = await _loadLocalPosts();
    final updated = localPosts
        .map(
          (p) => p.username == oldUsername
              ? Post(
                  id: p.id,
                  username: newUsername,
                  userAvatar: avatar,
                  contentText: p.contentText,
                  imageUrl: p.imageUrl,
                  videoUrl: p.videoUrl,
                  postType: p.postType,
                  timestamp: p.timestamp,
                  likes: p.likes,
                  likedBy: p.likedBy,
                  comments: p.comments,
                )
              : p,
        )
        .toList();
    await _saveLocalPosts(updated);
  }

  static Stream<List<Post>> streamAllPosts() {
    return _postsRef
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => Post.fromMap({
                  ...doc.data(),
                  'id': doc.id,
                }),
              )
              .toList(),
        );
  }

  static Stream<List<Post>> streamPostsByUsername(String username) {
    return _postsRef
        .where('username', isEqualTo: username)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => Post.fromMap({
                  ...doc.data(),
                  'id': doc.id,
                }),
              )
              .toList(),
        );
  }

  static Stream<Post?> streamPost(String postId) {
    return _postsRef.doc(postId).snapshots().map((snapshot) {
      if (!snapshot.exists) return null;
      final data = snapshot.data();
      if (data == null) return null;
      return Post.fromMap({...data, 'id': snapshot.id});
    });
  }

  static Future<void> toggleLike({
    required String postId,
    required String username,
  }) async {
    if (username.trim().isEmpty) return;
    await _ensureSignedIn();
    final docRef = _postsRef.doc(postId);

    try {
      await FirebaseFirestore.instance.runTransaction((transaction) async {
        final snapshot = await transaction.get(docRef);
        if (!snapshot.exists) return;
        final data = snapshot.data() ?? {};
        final likedBy = List<String>.from(data['likedBy'] ?? const <String>[]);
        final hasLiked = likedBy.contains(username);

        transaction.update(docRef, {
          'likes': FieldValue.increment(hasLiked ? -1 : 1),
          'likedBy': hasLiked
              ? FieldValue.arrayRemove([username])
              : FieldValue.arrayUnion([username]),
        });
      });
    } catch (_) {
      final localPosts = await _loadLocalPosts();
      final updated = localPosts
          .map(
            (p) {
              if (p.id != postId) return p;
              final likedBy = List<String>.from(p.likedBy);
              final hasLiked = likedBy.contains(username);
              if (hasLiked) {
                likedBy.remove(username);
              } else {
                likedBy.add(username);
              }
              final nextLikes =
                  ((p.likes + (hasLiked ? -1 : 1)).clamp(0, 1 << 31)).toInt();
              return Post(
                id: p.id,
                username: p.username,
                userAvatar: p.userAvatar,
                contentText: p.contentText,
                imageUrl: p.imageUrl,
                videoUrl: p.videoUrl,
                postType: p.postType,
                timestamp: p.timestamp,
                likes: nextLikes,
                likedBy: likedBy,
                comments: p.comments,
              );
            },
          )
          .toList();
      await _saveLocalPosts(updated);
    }
  }

  static Future<void> addComment({
    required String postId,
    required PostComment comment,
  }) async {
    await _ensureSignedIn();
    final docRef = _postsRef.doc(postId);
    try {
      await docRef.update({
        'comments': FieldValue.arrayUnion([comment.toMap()]),
      });
    } catch (_) {
      final localPosts = await _loadLocalPosts();
      final updated = localPosts
          .map(
            (p) => p.id == postId
                ? Post(
                    id: p.id,
                    username: p.username,
                    userAvatar: p.userAvatar,
                    contentText: p.contentText,
                    imageUrl: p.imageUrl,
                    videoUrl: p.videoUrl,
                    postType: p.postType,
                    timestamp: p.timestamp,
                    likes: p.likes,
                    likedBy: p.likedBy,
                    comments: [...p.comments, comment],
                  )
                : p,
          )
          .toList();
      await _saveLocalPosts(updated);
    }
  }

  // All mock/default data removed. All posts are now stored in Firestore.

  static Future<List<Post>> _loadLocalPosts() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_localPostsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> decoded = List<dynamic>.from(jsonDecode(raw));
      return decoded
          .map((e) => Post.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveLocalPost(Post post) async {
    final existing = await _loadLocalPosts();
    final updated = [post, ...existing];
    await _saveLocalPosts(updated);
  }

  static Future<void> _saveLocalPosts(List<Post> posts) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _localPostsKey,
      jsonEncode(posts.map((p) => p.toMap()).toList()),
    );
  }

  static Future<void> _notifyFollowers({
    required String postId,
    required String authorUsername,
    required String authorAvatar,
  }) async {
    final followers =
        await UserService.getFollowersForUser(authorUsername);
    if (followers.isEmpty) return;

    for (final follower in followers) {
      await NotificationService.addPostNotification(
        toUsername: follower,
        fromUsername: authorUsername,
        fromAvatar: authorAvatar,
        postId: postId,
      );
    }
  }
}
