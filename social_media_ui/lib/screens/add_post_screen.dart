import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/post.dart';
import '../services/post_service.dart';
import '../services/user_service.dart';
import '../utils/media_helper.dart';

class AddPostScreen extends StatefulWidget {
  const AddPostScreen({super.key});

  @override
  State<AddPostScreen> createState() => _AddPostScreenState();
}

class _AddPostScreenState extends State<AddPostScreen> {
  final TextEditingController _captionController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  Uint8List? _selectedImageBytes;
  XFile? _selectedImageFile;
  XFile? _selectedVideoFile;
  bool _isPosting = false;
  double _uploadProgress = 0;
  int _postType = 1;
  Map<String, dynamic>? _currentUser;
  bool _isLoadingUser = true;

  @override
  void initState() {
    super.initState();
    _loadCurrentUser();
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _loadCurrentUser() async {
    final user = await UserService.getCurrentUser();
    if (!mounted) {
      return;
    }

    setState(() {
      _currentUser = user;
      _isLoadingUser = false;
    });
  }

  Future<void> _pickImage() async {
    final image = await _picker.pickImage(source: ImageSource.gallery);
    if (image == null) {
      return;
    }

    final bytes = await image.readAsBytes();
    if (!mounted) {
      return;
    }

    setState(() {
      _selectedImageFile = image;
      _selectedImageBytes = bytes;
      _selectedVideoFile = null;
      _postType = 1;
    });
  }

  Future<void> _pickVideo() async {
    final video = await _picker.pickVideo(source: ImageSource.gallery);
    if (video == null) {
      return;
    }

    if (!mounted) {
      return;
    }

    setState(() {
      _selectedVideoFile = video;
      _selectedImageFile = null;
      _selectedImageBytes = null;
      _postType = 2;
    });
  }

  Future<void> _createPost() async {
    if (_selectedImageBytes == null && _selectedVideoFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an image or video first.')),
      );
      return;
    }

    if (_captionController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add a caption.')),
      );
      return;
    }

    if (_currentUser == null) {
      // Try to lazily reload the user; if still missing, block posting.
      final user = await UserService.getCurrentUser();
      if (user == null) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('User not found. Please log in again.'),
          ),
        );
        return;
      }
      _currentUser = user;
    }

    setState(() {
      _isPosting = true;
      _uploadProgress = 0;
    });

    try {
      const totalSteps = 40;
      for (var currentStep = 1; currentStep <= totalSteps; currentStep++) {
        await Future<void>.delayed(const Duration(milliseconds: 35));
        if (!mounted) {
          return;
        }

        setState(() {
          _uploadProgress = currentStep / totalSteps;
        });
      }

      final imageUrl = _selectedImageBytes == null
          ? null
          : MediaHelper.buildDataUri(
              _selectedImageBytes!,
              mimeType: MediaHelper.guessMimeType(_selectedImageFile?.path),
            );

      final newPost = Post(
        username: (_currentUser!['username'] ?? 'user').toString(),
        userAvatar: (_currentUser!['avatar'] ?? '').toString(),
        contentText: _captionController.text.trim(),
        imageUrl: imageUrl,
        videoUrl: _selectedVideoFile?.path,
        postType: _postType,
      );

      await PostService.addPost(newPost);

      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Post created successfully!'),
          backgroundColor: Colors.green,
        ),
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) {
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to upload post: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => _isPosting = false);
      }
    }
  }

  void _clearSelection() {
    setState(() {
      _selectedImageFile = null;
      _selectedImageBytes = null;
      _selectedVideoFile = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text('Create Post', style: TextStyle(color: Colors.white)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: ElevatedButton(
                onPressed:
                    _isPosting || _isLoadingUser ? null : _createPost,
                style: ElevatedButton.styleFrom(
                  backgroundColor: _isPosting
                      ? Colors.grey[800]
                      : const Color(0xFFFD1D1D),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                ),
                child: const Text(
                  'Post',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isPosting)
              Column(
                children: [
                  LinearProgressIndicator(
                    value: _uploadProgress,
                    backgroundColor: Colors.grey[800],
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFFFD1D1D),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Uploading... ${(_uploadProgress * 100).toInt()}%',
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            TextField(
              controller: _captionController,
              maxLines: 3,
              style: const TextStyle(color: Colors.white, fontSize: 16),
              decoration: const InputDecoration(
                hintText: 'Write a caption...',
                hintStyle: TextStyle(color: Colors.grey),
                border: InputBorder.none,
              ),
            ),
            const Divider(color: Colors.white24),
            const Text(
              'Add to your post',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            const SizedBox(height: 15),
            Row(
              children: [
                _buildAddButton(Icons.image, 'Image', _pickImage),
                const SizedBox(width: 15),
                _buildAddButton(Icons.videocam, 'Video', _pickVideo),
              ],
            ),
            const SizedBox(height: 20),
            if (_selectedImageBytes != null || _selectedVideoFile != null)
              Container(
                height: 300,
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: const Color(0xFF1F1F1F),
                ),
                child: Stack(
                  children: [
                    if (_selectedImageBytes != null)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.memory(
                          _selectedImageBytes!,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                        ),
                      )
                    else
                      Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(
                              Icons.videocam,
                              color: Colors.white,
                              size: 50,
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _selectedVideoFile?.name ?? 'Video selected',
                              style: const TextStyle(color: Colors.white),
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    if (!_isPosting)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: IconButton(
                          icon: const Icon(Icons.cancel, color: Colors.white70),
                          onPressed: _clearSelection,
                        ),
                      ),
                  ],
                ),
              )
            else
              Container(
                height: 200,
                width: double.infinity,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: const Color(0xFF1F1F1F),
                  border: Border.all(color: Colors.white24),
                ),
                child: const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.add_photo_alternate,
                        color: Colors.grey,
                        size: 50,
                      ),
                      SizedBox(height: 10),
                      Text(
                        'No media selected',
                        style: TextStyle(color: Colors.grey),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildAddButton(IconData icon, String label, VoidCallback onTap) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF1F1F1F),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              Icon(icon, color: Colors.white),
              const SizedBox(width: 8),
              Text(label, style: const TextStyle(color: Colors.white)),
            ],
          ),
        ),
      ),
    );
  }
}
