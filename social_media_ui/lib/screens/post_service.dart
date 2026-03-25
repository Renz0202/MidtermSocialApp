import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/post.dart';

class PostService {
  static const String _postsKey = 'all_posts';

  static Future<List<Post>> getAllPosts() async {
    final prefs = await SharedPreferences.getInstance();
    final String? postsJson = prefs.getString(_postsKey);

    if (postsJson != null) {
      List<dynamic> postsList = jsonDecode(postsJson);
      return postsList.map((post) => Post(
        username: post['username'],
        userAvatar: post['userAvatar'],
        contentText: post['contentText'],
        imageUrl: post['imageUrl'],
        videoUrl: post['videoUrl'],
        postType: post['postType'],
      )).toList();
    }

    // Return default posts directly (without ApiService)
    return _getDefaultPosts();
  }

  static List<Post> _getDefaultPosts() {
    return [
      Post(
        username: "travel_life",
        userAvatar: "https://i.pravatar.cc/150?img=1",
        contentText: "Just a sample image post! #SocialApp #Activity",
        imageUrl: "https://picsum.photos/400/600",
        postType: 1,
      ),
      Post(
        username: "meme_lord",
        userAvatar: "https://i.pravatar.cc/150?img=2",
        contentText: "When you try to be cool but... 😂 #Fail #Funny",
        videoUrl: "https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4",
        postType: 2,
      ),
      Post(
        username: "foodie_heaven",
        userAvatar: "https://i.pravatar.cc/150?img=3",
        contentText: "Delicious food today! 🍕🍔 #FoodBlog",
        imageUrl: "https://picsum.photos/400/500",
        postType: 1,
      ),
      Post(
        username: "prank_master",
        userAvatar: "https://i.pravatar.cc/150?img=4",
        contentText: "Wait for it... 😱 #Prank #EpicFail",
        videoUrl: "https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerEscapes.mp4",
        postType: 2,
      ),
    ];
  }

  static Future<void> addPost(Post post) async {
    final prefs = await SharedPreferences.getInstance();
    final List<Post> currentPosts = await getAllPosts();

    currentPosts.insert(0, post);

    List<Map<String, dynamic>> postsJson = currentPosts.map((p) => {
      'username': p.username,
      'userAvatar': p.userAvatar,
      'contentText': p.contentText,
      'imageUrl': p.imageUrl,
      'videoUrl': p.videoUrl,
      'postType': p.postType,
    }).toList();

    await prefs.setString(_postsKey, jsonEncode(postsJson));
  }
}