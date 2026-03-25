import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/message_service.dart';
import '../utils/media_helper.dart';

class ChatScreen extends StatefulWidget {
  final String username;
  final String? avatarUrl;

  const ChatScreen({
    super.key,
    required this.username,
    this.avatarUrl,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final List<Map<String, dynamic>> _messages = [];
  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();
  bool _isLoadingConversation = true;
  VoidCallback? _inboxListener;

  String get _resolvedAvatarUrl =>
      widget.avatarUrl ?? 'https://i.pravatar.cc/150?u=${widget.username}';

  @override
  void initState() {
    super.initState();
    _inboxListener = () => _loadConversation();
    MessageService.inboxVersion.addListener(_inboxListener!);
    _loadConversation();
  }

  @override
  void dispose() {
    if (_inboxListener != null) {
      MessageService.inboxVersion.removeListener(_inboxListener!);
    }
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _loadConversation() async {
    final messages = await MessageService.getMessagesForUser(
      username: widget.username,
      avatarUrl: widget.avatarUrl,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _messages
        ..clear()
        ..addAll(messages);
      _isLoadingConversation = false;
    });
    _scrollToBottom();
  }

  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _sendMessage(String text) async {
    final message = text.trim();
    if (message.isEmpty) {
      return;
    }

    final outgoingMessage = {
      'sender': 'user',
      'text': message,
      'timestamp': DateTime.now().toIso8601String(),
    };

    setState(() {
      _messages.add(outgoingMessage);
    });
    _controller.clear();
    _scrollToBottom();

    await MessageService.sendMessage(
      username: widget.username,
      avatarUrl: _resolvedAvatarUrl,
      text: message,
    );
  }

  Future<void> _sendImage() async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked == null) return;
    final bytes = await picked.readAsBytes();
    final dataUri = MediaHelper.buildDataUri(
      bytes,
      mimeType: MediaHelper.guessMimeType(picked.path),
    );

    final outgoingMessage = {
      'sender': 'user',
      'text': '',
      'imageUrl': dataUri,
      'timestamp': DateTime.now().toIso8601String(),
    };

    setState(() {
      _messages.add(outgoingMessage);
    });
    _scrollToBottom();

    await MessageService.sendMessage(
      username: widget.username,
      avatarUrl: _resolvedAvatarUrl,
      text: '',
      imageUrl: dataUri,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: Colors.blue[100],
              backgroundImage: NetworkImage(_resolvedAvatarUrl),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.username,
                  style: const TextStyle(
                    color: Colors.black,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const Text(
                  'Online',
                  style: TextStyle(color: Colors.green, fontSize: 12),
                ),
              ],
            ),
          ],
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _isLoadingConversation
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) {
                      final message = _messages[index];
                      final isUser = message['sender'] == 'user';

                      return Align(
                        alignment: isUser
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: MediaQuery.of(context).size.width * 0.75,
                          ),
                          child: Container(
                            margin: const EdgeInsets.symmetric(vertical: 6),
                            padding: const EdgeInsets.symmetric(
                              vertical: 12,
                              horizontal: 16,
                            ),
                            decoration: BoxDecoration(
                              color: isUser
                                  ? const Color(0xFF007AFF)
                                  : Colors.white,
                              borderRadius: BorderRadius.only(
                                topLeft: const Radius.circular(20),
                                topRight: const Radius.circular(20),
                                bottomLeft: Radius.circular(isUser ? 20 : 0),
                                bottomRight: Radius.circular(isUser ? 0 : 20),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.05),
                                  blurRadius: 5,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if ((message['text'] ?? '').toString().isNotEmpty)
                                  Text(
                                    message['text']!.toString(),
                                    style: TextStyle(
                                      color:
                                          isUser ? Colors.white : Colors.black87,
                                      fontSize: 15,
                                    ),
                                  ),
                                if ((message['imageUrl'] ?? '').toString().isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8.0, bottom: 4),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(10),
                                      child: MediaHelper.buildImage(
                                        (message['imageUrl'] ?? '').toString(),
                                        width: 220,
                                        height: 220,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 4),
                                Text(
                                  MessageService.formatMessageTime(message),
                                  style: TextStyle(
                                    color:
                                        isUser ? Colors.white70 : Colors.grey,
                                    fontSize: 10,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          _buildMessageComposer(),
        ],
      ),
    );
  }

  Widget _buildMessageComposer() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.grey[200]!)),
      ),
      child: SafeArea(
        child: Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF0F2F5),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: TextField(
                  controller: _controller,
                  decoration: const InputDecoration(
                    hintText: 'Type a message...',
                    border: InputBorder.none,
                  ),
                  onSubmitted: (value) => _sendMessage(value),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton(
              onPressed: _sendImage,
              icon: const Icon(Icons.image, color: Color(0xFF007AFF)),
            ),
            GestureDetector(
              onTap: () => _sendMessage(_controller.text),
              child: const CircleAvatar(
                backgroundColor: Color(0xFF007AFF),
                child: Icon(Icons.send, color: Colors.white, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
