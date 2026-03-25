class User {
  final String username;
  final String email;
  final String password;
  final String avatar;
  final String bio;
  final List<String> followers;
  final List<String> following;
  final List<String> posts;

  User({
    required this.username,
    required this.email,
    required this.password,
    this.avatar = "https://i.pravatar.cc/150",
    this.bio = "Hello! I'm using SocialTok",
    this.followers = const [],
    this.following = const [],
    this.posts = const [],
  });

  Map<String, dynamic> toJson() => {
    'username': username,
    'email': email,
    'password': password,
    'avatar': avatar,
    'bio': bio,
    'followers': followers,
    'following': following,
    'posts': posts,
  };

  factory User.fromJson(Map<String, dynamic> json) => User(
    username: json['username'],
    email: json['email'],
    password: json['password'],
    avatar: json['avatar'] ?? "https://i.pravatar.cc/150",
    bio: json['bio'] ?? "Hello! I'm using SocialTok",
    followers: List<String>.from(json['followers'] ?? []),
    following: List<String>.from(json['following'] ?? []),
    posts: List<String>.from(json['posts'] ?? []),
  );
}