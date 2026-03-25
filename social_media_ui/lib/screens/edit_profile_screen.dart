import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/post_service.dart';
import '../services/story_service.dart';
import '../services/user_service.dart';
import '../utils/media_helper.dart';

class EditProfileScreen extends StatefulWidget {
  final String currentName;
  final String currentUsername;
  final String currentPronouns;
  final String currentBio;
  final String currentAvatar;
  final Function(String, String, String, String) onSave;

  const EditProfileScreen({
    super.key,
    required this.currentName,
    required this.currentUsername,
    required this.currentPronouns,
    required this.currentBio,
    required this.currentAvatar,
    required this.onSave,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final ImagePicker _picker = ImagePicker();
  late TextEditingController _nameController;
  late TextEditingController _usernameController;
  late TextEditingController _pronounsController;
  late TextEditingController _bioController;
  late String _selectedAvatar;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
    _usernameController = TextEditingController(text: widget.currentUsername);
    _pronounsController = TextEditingController(text: widget.currentPronouns);
    _bioController = TextEditingController(text: widget.currentBio);
    _selectedAvatar = widget.currentAvatar;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _usernameController.dispose();
    _pronounsController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  Future<void> _pickProfileImage() async {
    final pickedFile = await _picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 256,
      maxHeight: 256,
      imageQuality: 70,
    );
    if (pickedFile == null) {
      return;
    }

    try {
      final bytes = await pickedFile.readAsBytes();
      final avatar = MediaHelper.buildDataUri(
        bytes,
        mimeType: MediaHelper.guessMimeType(pickedFile.path),
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _selectedAvatar = avatar;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to load image')),
      );
    }
  }

  Future<void> _saveProfile() async {
    final newName = _nameController.text.trim();
    final newUsername = _usernameController.text.trim();
    final newPronouns = _pronounsController.text.trim();
    final newBio = _bioController.text.trim();

    if (newName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Name cannot be empty')),
      );
      return;
    }

    if (newUsername.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Username cannot be empty')),
      );
      return;
    }

    try {
      final currentUser = await UserService.getCurrentUser();
      if (currentUser == null) {
        throw StateError('No logged in user');
      }

      final isUsernameAvailable = await UserService.isUsernameAvailable(
        newUsername,
        excludingEmail: (currentUser['email'] ?? '').toString(),
      );
      if (!isUsernameAvailable) {
        if (!mounted) {
          return;
        }

        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('That username is already taken')),
        );
        return;
      }

      final oldUsername = (currentUser['username'] ?? '').toString();
      final updatedUser = await UserService.updateProfile(
        email: (currentUser['email'] ?? '').toString(),
        displayName: newName,
        username: newUsername,
        pronouns: newPronouns,
        bio: newBio,
        avatar: _selectedAvatar,
      );

      await PostService.updateUserDetails(
        oldUsername: oldUsername,
        newUsername: (updatedUser['username'] ?? newUsername).toString(),
        avatar: (updatedUser['avatar'] ?? _selectedAvatar).toString(),
      );
      await StoryService.updateUserDetails(
        oldUsername: oldUsername,
        newUsername: (updatedUser['username'] ?? newUsername).toString(),
        avatar: (updatedUser['avatar'] ?? _selectedAvatar).toString(),
      );

      widget.onSave(newName, newUsername, newPronouns, newBio);

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated successfully!')),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final avatarProvider = MediaHelper.imageProvider(_selectedAvatar);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Edit Profile', style: TextStyle(color: Colors.black)),
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          TextButton(
            onPressed: _saveProfile,
            child: const Text(
              'Save',
              style: TextStyle(
                color: Color(0xFFFD1D1D),
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            const SizedBox(height: 20),
            CircleAvatar(
              radius: 42,
              backgroundColor: Colors.grey[200],
              backgroundImage: avatarProvider,
              child: avatarProvider == null
                  ? const Icon(
                      Icons.person,
                      color: Colors.black54,
                      size: 30,
                    )
                  : null,
            ),
            TextButton(
              onPressed: _pickProfileImage,
              child: const Text(
                'Edit picture',
                style: TextStyle(
                  color: Color(0xFFFD1D1D),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Name',
                labelStyle: const TextStyle(color: Colors.grey),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: Color(0xFFFD1D1D),
                    width: 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _usernameController,
              decoration: InputDecoration(
                labelText: 'Username',
                labelStyle: const TextStyle(color: Colors.grey),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: Color(0xFFFD1D1D),
                    width: 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _pronounsController,
              decoration: InputDecoration(
                labelText: 'Pronouns',
                labelStyle: const TextStyle(color: Colors.grey),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: Color(0xFFFD1D1D),
                    width: 2,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              controller: _bioController,
              maxLines: 4,
              decoration: InputDecoration(
                labelText: 'Bio',
                labelStyle: const TextStyle(color: Colors.grey),
                alignLabelWithHint: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(
                    color: Color(0xFFFD1D1D),
                    width: 2,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
