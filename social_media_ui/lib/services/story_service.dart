import 'dart:io';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/story.dart';

class StoryService {
  static final _storiesRef = FirebaseFirestore.instance.collection('stories');
  static final _storageRef =
      FirebaseStorage.instance.ref().child('story_media');
  static const String _localStoriesKey = 'local_stories';

  static Future<void> _ensureSignedIn() async {
    final auth = FirebaseAuth.instance;
    if (auth.currentUser != null) return;
    await auth.signInAnonymously();
  }

  static Future<List<Story>> getStories() async {
    try {
      final querySnapshot =
          await _storiesRef.orderBy('timestamp', descending: true).get();
      return querySnapshot.docs
          .map(
            (doc) => Story.fromMap({
              ...doc.data(),
              'id': doc.id,
            }),
          )
          .toList();
    } on FirebaseException {
      return _loadLocalStories();
    } catch (_) {
      return _loadLocalStories();
    }
  }

  static Stream<List<Story>> streamStories() {
    return _storiesRef
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map(
                (doc) => Story.fromMap({
                  ...doc.data(),
                  'id': doc.id,
                }),
              )
              .toList(),
        );
  }

  static Future<String?> uploadMedia(File file,
      {required String storyId}) async {
    await _ensureSignedIn();
    final ext = file.path.split('.').last;
    final ref = _storageRef.child('$storyId.$ext');
    final uploadTask = await ref.putFile(file);
    return await uploadTask.ref.getDownloadURL();
  }

  static Future<void> addStory(Story story, {File? imageFile}) async {
    await _ensureSignedIn();
    String imageUrl = story.imageUrl;
    final storyId = _storiesRef.doc().id;

    if (imageFile != null) {
      final uploadedUrl = await uploadMedia(imageFile, storyId: storyId);
      if (uploadedUrl != null) {
        imageUrl = uploadedUrl;
      }
    }

    final storyData = story.toMap();
    storyData['imageUrl'] = imageUrl;
    storyData['timestamp'] = FieldValue.serverTimestamp();
    storyData['id'] = storyId;

    try {
      await _storiesRef.doc(storyId).set(storyData);
    } on FirebaseException {
      final localStory = story.copyWith(
        id: storyId,
        imageUrl: imageUrl,
        timestamp: DateTime.now(),
      );
      await _saveLocalStory(localStory);
    }
  }

  static Future<void> markViewed(String storyId) async {
    await _ensureSignedIn();
    try {
      final querySnapshot =
          await _storiesRef.where('id', isEqualTo: storyId).get();
      for (final doc in querySnapshot.docs) {
        await doc.reference.update({'viewed': true});
      }
    } catch (_) {
      final stories = await _loadLocalStories();
      final updated = stories
          .map((s) => s.id == storyId ? s.copyWith(viewed: true) : s)
          .toList();
      await _saveLocalStories(updated);
    }
  }

  static Future<void> updateHighlightStatus({
    required String storyId,
    required bool isHighlighted,
  }) async {
    await _ensureSignedIn();
    try {
      final querySnapshot =
          await _storiesRef.where('id', isEqualTo: storyId).get();
      for (final doc in querySnapshot.docs) {
        await doc.reference.update({'isHighlighted': isHighlighted});
      }
    } catch (_) {
      final stories = await _loadLocalStories();
      final updated = stories
          .map((s) => s.id == storyId ? s.copyWith(isHighlighted: isHighlighted) : s)
          .toList();
      await _saveLocalStories(updated);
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
          await _storiesRef.where('username', isEqualTo: oldUsername).get();
      for (final doc in querySnapshot.docs) {
        batch.update(doc.reference, {
          'username': newUsername,
          'userAvatar': avatar,
        });
      }
      await batch.commit();
    } catch (_) {
      // ignore Firestore failure
    }

    final stories = await _loadLocalStories();
    final updated = stories
        .map(
          (s) => s.username == oldUsername
              ? s.copyWith(username: newUsername, userAvatar: avatar)
              : s,
        )
        .toList();
    await _saveLocalStories(updated);
  }

  // All mock/default data removed. All stories are now stored in Firestore.

  static Future<List<Story>> _loadLocalStories() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_localStoriesKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final List<dynamic> decoded = List<dynamic>.from(jsonDecode(raw));
      return decoded
          .map((e) => Story.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> _saveLocalStory(Story story) async {
    final existing = await _loadLocalStories();
    final updated = [story, ...existing];
    await _saveLocalStories(updated);
  }

  static Future<void> _saveLocalStories(List<Story> stories) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _localStoriesKey,
      jsonEncode(stories.map((s) => s.toMap()).toList()),
    );
  }
}
