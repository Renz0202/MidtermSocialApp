import '../models/post.dart';

class ApiService {
  static List<Post> getPosts() {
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
}