import 'package:flutter/material.dart';

class UserListScreen extends StatelessWidget {
  final String title;
  final List<String> users;

  const UserListScreen({super.key, required this.title, required this.users});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
      ),
      body: ListView.separated(
        itemCount: users.length,
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          final username = users[index];
          return ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person)),
            title: Text(username),
          );
        },
      ),
    );
  }
}
