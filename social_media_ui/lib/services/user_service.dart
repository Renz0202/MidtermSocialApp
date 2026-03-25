import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'notification_service.dart';

class UserService {
  // Disable Firestore writes after a permission error so the app can keep working locally.
  static bool _firestoreDisabled = false;

  /// Save user data to Firestore (users collection)
  static Future<void> saveUserToFirestore(Map<String, dynamic> user) async {
    if (_firestoreDisabled) {
      return; // Skip remote writes once permissions fail.
    }

    final usersRef = FirebaseFirestore.instance.collection('users');
    try {
      // Use email as document ID for uniqueness
      await usersRef.doc(user['email']).set(user);
      // Log the saved user email for debugging without escaping the interpolation.
      print('User saved to Firestore: ${user['email']}');
    } on FirebaseException catch (e) {
      // If permissions are denied, disable further attempts and fall back to local storage only.
      if (e.code == 'permission-denied') {
        _firestoreDisabled = true;
        print('Firestore permission denied; disabling remote writes.');
      } else {
        print('Failed to save user to Firestore (FirebaseException): $e');
      }
    } catch (e) {
      print('Failed to save user to Firestore: $e');
    }
  }

  static const String _usersKey = 'users';
  static const String _currentUserKey = 'currentUser';

  static Future<List<Map<String, dynamic>>> getUsers() async {
    final prefs = await SharedPreferences.getInstance();
    final rawUsers = prefs.getString(_usersKey);

    if (rawUsers == null) {
      const empty = <Map<String, dynamic>>[];
      await _saveUsers(empty);
      return empty;
    }

    final storedUsers = (jsonDecode(rawUsers) as List<dynamic>)
        .map((user) => normalizeUser(Map<String, dynamic>.from(user)))
        .where((user) {
      final email = (user['email'] ?? '').toString().toLowerCase();
      final password = (user['password'] ?? '').toString();
      final isSeed = email.endsWith('@socialtok.dev') && password == 'socialtok';
      return !isSeed;
    }).toList();

    // Persist without the filtered seed/demo users so next read stays clean.
    await _saveUsers(storedUsers);
    return storedUsers;
  }

  static Future<Map<String, dynamic>?> getCurrentUser() async {
    final prefs = await SharedPreferences.getInstance();
    final rawCurrentUser = prefs.getString(_currentUserKey);

    if (rawCurrentUser == null) {
      return null;
    }

    final users = await getUsers();
    Map<String, dynamic>? refreshedUser;

    if (rawCurrentUser.trim().startsWith('{')) {
      final currentUser = normalizeUser(
        Map<String, dynamic>.from(jsonDecode(rawCurrentUser) as Map),
      );
      refreshedUser = users.cast<Map<String, dynamic>?>().firstWhere(
            (user) => user?['email'] == currentUser['email'],
            orElse: () => currentUser,
          );
    } else {
      final normalizedEmail = rawCurrentUser.trim().toLowerCase();
      refreshedUser = users.cast<Map<String, dynamic>?>().firstWhere(
            (user) => user?['email'] == normalizedEmail,
            orElse: () => null,
          );
    }

    if (refreshedUser == null) {
      return null;
    }

    await setCurrentUser(refreshedUser);
    return refreshedUser;
  }

  static Future<void> setCurrentUser(Map<String, dynamic> user) async {
    final prefs = await SharedPreferences.getInstance();
    final normalizedUser = normalizeUser(user);
    await prefs.setString(
      _currentUserKey,
      (normalizedUser['email'] ?? '').toString().trim().toLowerCase(),
    );
  }

  static Future<Map<String, dynamic>?> authenticate(
    String email,
    String password,
  ) async {
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedPassword = password.trim();
    final users = await getUsers();

    for (final user in users) {
      if (user['email'] == normalizedEmail &&
          user['password'] == normalizedPassword) {
        await setCurrentUser(user);
        return user;
      }
    }

    return null;
  }

  static Future<Map<String, dynamic>> registerUser({
    required String username,
    required String email,
    required String password,
  }) async {
    final users = await getUsers();
    final normalizedEmail = email.trim().toLowerCase();
    final normalizedUsername = username.trim();

    final emailExists = users.any((user) => user['email'] == normalizedEmail);
    if (emailExists) {
      throw StateError('Email already registered');
    }

    final usernameExists = users.any(
      (user) => user['username'] == normalizedUsername,
    );
    if (usernameExists) {
      throw StateError('Username already taken');
    }

    final newUser = normalizeUser({
      'username': normalizedUsername,
      'displayName': normalizedUsername,
      'email': normalizedEmail,
      'password': password.trim(),
      'avatar': 'https://i.pravatar.cc/150?u=$normalizedUsername',
      'bio': "Hello! I'm using SocialTok",
      'followers': <String>[],
      'following': <String>[],
      'followRequestsSent': <String>[],
      'followRequestsReceived': <String>[],
      'lastActive': DateTime.now().toIso8601String(),
      'isOnline': true,
    });

    users.add(newUser);
    await _saveUsers(users);
    // Save to Firestore as well
    await saveUserToFirestore(newUser);
    return newUser;
  }

  static Future<Map<String, dynamic>?> findUserByUsername(
      String username) async {
    final users = await getUsers();
    final normalizedUsername = username.trim();
    for (final user in users) {
      if (user['username'] == normalizedUsername) {
        return user;
      }
    }
    return null;
  }

  static Future<List<String>> getFollowersForUser(String username) async {
    final users = await getUsers();
    final normalizedUsername = username.trim();
    final targetUser = users.cast<Map<String, dynamic>?>().firstWhere(
          (user) => user?['username'] == normalizedUsername,
          orElse: () => null,
        );
    if (targetUser == null) {
      return <String>[];
    }
    return List<String>.from(targetUser['followers'] ?? const <String>[]);
  }

  static bool isUserOnline(Map<String, dynamic>? user,
      {Duration threshold = const Duration(minutes: 2)}) {
    if (user == null) return false;
    final isOnline = user['isOnline'] == true;
    final lastActiveString = (user['lastActive'] ?? '').toString();
    final lastActive = DateTime.tryParse(lastActiveString);
    if (lastActive == null) return isOnline;
    return isOnline && DateTime.now().difference(lastActive) <= threshold;
  }

  static Future<void> setCurrentUserOnlineStatus(bool online) async {
    final currentUser = await getCurrentUser();
    if (currentUser == null) return;
    final users = await getUsers();
    final normalizedEmail = (currentUser['email'] ?? '').toString();

    final updatedUsers = users.map((user) {
      if (user['email'] != normalizedEmail) return user;
      return normalizeUser({
        ...user,
        'isOnline': online,
        'lastActive': DateTime.now().toIso8601String(),
      });
    }).toList();

    await _saveUsers(updatedUsers);
    final refreshed = updatedUsers.firstWhere(
      (u) => u['email'] == normalizedEmail,
      orElse: () => currentUser,
    );
    await setCurrentUser(refreshed);
  }

  static Future<List<Map<String, dynamic>>> getDiscoverableUsers({
    String query = '',
    bool excludeCurrentUser = true,
  }) async {
    final users = await getUsers();
    final currentUser = excludeCurrentUser ? await getCurrentUser() : null;
    final normalizedQuery = query.trim().toLowerCase();

    return users.where((user) {
      if (excludeCurrentUser &&
          currentUser != null &&
          user['email'] == currentUser['email']) {
        return false;
      }

      if (normalizedQuery.isEmpty) {
        return true;
      }

      final username = (user['username'] as String).toLowerCase();
      final displayName = (user['displayName'] as String).toLowerCase();
      final bio = (user['bio'] as String).toLowerCase();

      return username.contains(normalizedQuery) ||
          displayName.contains(normalizedQuery) ||
          bio.contains(normalizedQuery);
    }).toList();
  }

  static Future<Map<String, dynamic>> updateProfile({
    required String email,
    String? displayName,
    String? username,
    String? pronouns,
    String? bio,
    String? avatar,
  }) async {
    final users = await getUsers();
    final normalizedEmail = email.trim().toLowerCase();
    final updatedUsers = <Map<String, dynamic>>[];
    Map<String, dynamic>? updatedUser;

    for (final user in users) {
      if (user['email'] != normalizedEmail) {
        updatedUsers.add(user);
        continue;
      }

      final nextUser = normalizeUser({
        ...user,
        if (displayName != null) 'displayName': displayName.trim(),
        if (displayName != null) 'name': displayName.trim(),
        if (username != null) 'username': username.trim(),
        if (pronouns != null) 'pronouns': pronouns.trim(),
        if (bio != null) 'bio': bio.trim(),
        if (avatar != null) 'avatar': avatar,
      });
      updatedUsers.add(nextUser);
      updatedUser = nextUser;
    }

    if (updatedUser == null) {
      throw StateError('User not found');
    }

    await _saveUsers(updatedUsers);
    final currentUser = await getCurrentUser();
    if (currentUser != null && currentUser['email'] == normalizedEmail) {
      await setCurrentUser(updatedUser);
    }

    return updatedUser;
  }

  static Future<bool> isUsernameAvailable(
    String username, {
    String? excludingEmail,
  }) async {
    final users = await getUsers();
    final normalizedUsername = username.trim();
    final normalizedExcludingEmail = excludingEmail?.trim().toLowerCase();

    return !users.any(
      (user) =>
          user['username'] == normalizedUsername &&
          user['email'] != normalizedExcludingEmail,
    );
  }

  static Future<bool> toggleFollow(String targetUsername) async {
    // Deprecated: keep for backward compatibility; now delegates to request/unfollow.
    final currentUser = await getCurrentUser();
    if (currentUser == null) {
      throw StateError('No logged in user');
    }

    final following = List<String>.from(currentUser['following'] as List);
    final hasRequested = List<String>.from(
      currentUser['followRequestsSent'] ?? const <String>[],
    ).contains(targetUsername);

    if (following.contains(targetUsername)) {
      await unfollow(targetUsername);
      return false;
    }

    if (hasRequested) {
      await cancelFollowRequest(targetUsername);
      return false;
    }

    await sendFollowRequest(targetUsername);
    return false;
  }

  static Future<String?> resetPassword(String email) async {
    final normalizedEmail = email.trim().toLowerCase();
    final users = await getUsers();
    const temporaryPassword = 'social123';
    var updated = false;

    final updatedUsers = users.map((user) {
      if (user['email'] != normalizedEmail) {
        return user;
      }

      updated = true;
      return normalizeUser({...user, 'password': temporaryPassword});
    }).toList();

    if (!updated) {
      return null;
    }

    await _saveUsers(updatedUsers);

    final currentUser = await getCurrentUser();
    if (currentUser != null && currentUser['email'] == normalizedEmail) {
      await setCurrentUser(
        updatedUsers.firstWhere((user) => user['email'] == normalizedEmail),
      );
    }

    return temporaryPassword;
  }

  static Future<Map<String, dynamic>> signInWithProvider(
      String provider) async {
    final users = await getUsers();
    final normalizedProvider = provider.toLowerCase();
    final generatedUsername = '${normalizedProvider}_demo';
    final generatedEmail = '$generatedUsername@socialtok.dev';

    final existingUser = users.cast<Map<String, dynamic>?>().firstWhere(
          (user) => user?['email'] == generatedEmail,
          orElse: () => null,
        );

    final user = existingUser ??
        normalizeUser({
          'username': generatedUsername,
          'displayName': '${_capitalize(provider)} User',
          'email': generatedEmail,
          'password': normalizedProvider,
          'avatar': 'https://i.pravatar.cc/150?u=$generatedUsername',
          'bio': 'Signed in with ${_capitalize(provider)} demo access.',
          'followers': <String>[],
          'following': <String>[],
        });

    if (existingUser == null) {
      users.add(user);
      await _saveUsers(users);
    }

    await setCurrentUser(user);
    return user;
  }

  static Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_currentUserKey);
  }

  static Future<void> sendFollowRequest(String targetUsername) async {
    final currentUser = await getCurrentUser();
    if (currentUser == null) {
      throw StateError('No logged in user');
    }

    if (targetUsername.trim().isEmpty ||
        targetUsername == currentUser['username']) {
      return;
    }

    final users = await getUsers();
    final currentUsername = currentUser['username'] as String;

    Map<String, dynamic>? targetUser = users.firstWhere(
      (user) => user['username'] == targetUsername,
      orElse: () => <String, dynamic>{},
    );
    if (targetUser.isEmpty) {
      targetUser = normalizeUser({
        'username': targetUsername,
        'displayName': targetUsername,
        'email': '$targetUsername@socialtok.dev',
        'password': 'socialtok',
        'avatar': 'https://i.pravatar.cc/150?u=$targetUsername',
        'bio': "Hello! I'm using SocialTok",
        'followers': <String>[],
        'following': <String>[],
        'followRequestsSent': <String>[],
        'followRequestsReceived': <String>[],
      });
      users.add(targetUser);
    }

    final updatedUsers = users.map((user) {
      if (user['username'] == currentUsername) {
        final sent = List<String>.from(
          user['followRequestsSent'] ?? const <String>[],
        );
        if (!sent.contains(targetUsername)) {
          sent.add(targetUsername);
        }
        return normalizeUser({...user, 'followRequestsSent': sent});
      }

      if (user['username'] == targetUsername) {
        final received = List<String>.from(
          user['followRequestsReceived'] ?? const <String>[],
        );
        if (!received.contains(currentUsername)) {
          received.add(currentUsername);
        }
        return normalizeUser({...user, 'followRequestsReceived': received});
      }

      return user;
    }).toList();

    await _saveUsers(updatedUsers);
    final refreshedCurrentUser = updatedUsers.firstWhere(
      (user) => user['username'] == currentUsername,
      orElse: () => currentUser,
    );
    await setCurrentUser(refreshedCurrentUser);

    await NotificationService.addFollowRequestNotification(
      toUsername: targetUsername,
      fromUsername: currentUsername,
      fromAvatar: (refreshedCurrentUser['avatar'] ?? '').toString(),
    );
  }

  static Future<void> cancelFollowRequest(String targetUsername) async {
    final currentUser = await getCurrentUser();
    if (currentUser == null) {
      throw StateError('No logged in user');
    }

    final users = await getUsers();
    final currentUsername = currentUser['username'] as String;

    final updatedUsers = users.map((user) {
      if (user['username'] == currentUsername) {
        final sent = List<String>.from(
          user['followRequestsSent'] ?? const <String>[],
        )..remove(targetUsername);
        return normalizeUser({...user, 'followRequestsSent': sent});
      }

      if (user['username'] == targetUsername) {
        final received = List<String>.from(
          user['followRequestsReceived'] ?? const <String>[],
        )..remove(currentUsername);
        return normalizeUser({...user, 'followRequestsReceived': received});
      }
      return user;
    }).toList();

    await _saveUsers(updatedUsers);
    final refreshedCurrentUser = updatedUsers.firstWhere(
      (user) => user['username'] == currentUsername,
      orElse: () => currentUser,
    );
    await setCurrentUser(refreshedCurrentUser);

    await NotificationService.removeFollowRequestNotification(
      toUsername: targetUsername,
      fromUsername: currentUsername,
    );
  }

  static Future<bool> acceptFollowRequest(String fromUsername) async {
    final currentUser = await getCurrentUser();
    if (currentUser == null) {
      throw StateError('No logged in user');
    }
    final users = await getUsers();
    final currentUsername = currentUser['username'] as String;

    bool hadRequest = false;

    final updatedUsers = users.map((user) {
      if (user['username'] == currentUsername) {
        final received = List<String>.from(
          user['followRequestsReceived'] ?? const <String>[],
        );
        hadRequest = received.remove(fromUsername) || hadRequest;
        final followers = List<String>.from(user['followers'] ?? const <String>[]);
        if (!followers.contains(fromUsername)) {
          followers.add(fromUsername);
        }
        return normalizeUser({
          ...user,
          'followRequestsReceived': received,
          'followers': followers,
        });
      }

      if (user['username'] == fromUsername) {
        final sent = List<String>.from(
          user['followRequestsSent'] ?? const <String>[],
        )..remove(currentUsername);
        final following =
            List<String>.from(user['following'] ?? const <String>[]);
        if (!following.contains(currentUsername)) {
          following.add(currentUsername);
        }
        return normalizeUser({
          ...user,
          'followRequestsSent': sent,
          'following': following,
        });
      }
      return user;
    }).toList();

    if (!hadRequest) {
      return false;
    }

    await _saveUsers(updatedUsers);
    final refreshedCurrentUser = updatedUsers.firstWhere(
      (user) => user['username'] == currentUsername,
      orElse: () => currentUser,
    );
    await setCurrentUser(refreshedCurrentUser);

    await NotificationService.removeFollowRequestNotification(
      toUsername: currentUsername,
      fromUsername: fromUsername,
    );

    await NotificationService.addFollowAcceptedNotification(
      toUsername: fromUsername,
      fromUsername: currentUsername,
      fromAvatar: (refreshedCurrentUser['avatar'] ?? '').toString(),
    );
    return true;
  }

  static Future<void> ignoreFollowRequest(String fromUsername) async {
    final currentUser = await getCurrentUser();
    if (currentUser == null) {
      throw StateError('No logged in user');
    }
    final users = await getUsers();
    final currentUsername = currentUser['username'] as String;

    final updatedUsers = users.map((user) {
      if (user['username'] == currentUsername) {
        final received = List<String>.from(
          user['followRequestsReceived'] ?? const <String>[],
        )..remove(fromUsername);
        return normalizeUser({...user, 'followRequestsReceived': received});
      }
      if (user['username'] == fromUsername) {
        final sent = List<String>.from(
          user['followRequestsSent'] ?? const <String>[],
        )..remove(currentUsername);
        return normalizeUser({...user, 'followRequestsSent': sent});
      }
      return user;
    }).toList();

    await _saveUsers(updatedUsers);
    await setCurrentUser(
      updatedUsers.firstWhere(
        (user) => user['username'] == currentUsername,
        orElse: () => currentUser,
      ),
    );

    await NotificationService.removeFollowRequestNotification(
      toUsername: currentUsername,
      fromUsername: fromUsername,
    );
  }

  static Future<void> unfollow(String targetUsername) async {
    final currentUser = await getCurrentUser();
    if (currentUser == null) {
      throw StateError('No logged in user');
    }

    final users = await getUsers();
    final currentUsername = currentUser['username'] as String;

    final updatedUsers = users.map((user) {
      if (user['username'] == currentUsername) {
        final following =
            List<String>.from(user['following'] ?? const <String>[]);
        following.remove(targetUsername);
        return normalizeUser({...user, 'following': following});
      }
      if (user['username'] == targetUsername) {
        final followers =
            List<String>.from(user['followers'] ?? const <String>[]);
        followers.remove(currentUsername);
        return normalizeUser({...user, 'followers': followers});
      }
      return user;
    }).toList();

    await _saveUsers(updatedUsers);
    await setCurrentUser(
      updatedUsers.firstWhere(
        (user) => user['username'] == currentUsername,
        orElse: () => currentUser,
      ),
    );
  }

  static Map<String, dynamic> normalizeUser(Map<String, dynamic> user) {
    final username = (user['username'] ?? 'user').toString().trim();
    final displayName =
        (user['displayName'] ?? user['name'] ?? username).toString().trim();
    final pronouns = (user['pronouns'] ?? '').toString().trim();
    final followRequestsSent =
        List<String>.from(user['followRequestsSent'] ?? const <String>[]);
    final followRequestsReceived =
        List<String>.from(user['followRequestsReceived'] ?? const <String>[]);
    final lastActiveRaw = (user['lastActive'] ?? '').toString();
    final lastActive = DateTime.tryParse(lastActiveRaw);
    final isOnline = user['isOnline'] == true;

    return {
      'username': username,
      'displayName': displayName.isEmpty ? username : displayName,
      'name': displayName.isEmpty ? username : displayName,
      'pronouns': pronouns,
      'email': (user['email'] ?? '$username@socialtok.dev')
          .toString()
          .trim()
          .toLowerCase(),
      'password': (user['password'] ?? 'socialtok').toString(),
      'avatar': (user['avatar'] ?? 'https://i.pravatar.cc/150?u=$username')
          .toString(),
      'bio': (user['bio'] ?? "Hello! I'm using SocialTok").toString(),
      'followers': List<String>.from(user['followers'] ?? const <String>[]),
      'following': List<String>.from(user['following'] ?? const <String>[]),
      'followRequestsSent': followRequestsSent,
      'followRequestsReceived': followRequestsReceived,
      'lastActive': lastActive?.toIso8601String() ??
          (lastActiveRaw.isNotEmpty ? lastActiveRaw : DateTime.now().toIso8601String()),
      'isOnline': isOnline,
    };
  }

  static Future<void> _saveUsers(List<Map<String, dynamic>> users) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _usersKey,
      jsonEncode(users.map(normalizeUser).toList()),
    );
  }

  static String _capitalize(String value) {
    if (value.isEmpty) {
      return value;
    }

    return '${value[0].toUpperCase()}${value.substring(1).toLowerCase()}';
  }
}
