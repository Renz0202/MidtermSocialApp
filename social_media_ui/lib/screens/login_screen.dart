import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/user_service.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _usernameController = TextEditingController();
  bool isLoading = false;
  bool isSignUp = false;
  bool _obscurePassword = true;
  String _greeting = '';
  Timer? _greetingTimer;

  @override
  void initState() {
    super.initState();
    _loadLastEmail();
    _startGreetingTicker();
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _usernameController.dispose();
    _greetingTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadLastEmail() async {
    final prefs = await SharedPreferences.getInstance();
    final lastEmail = prefs.getString('lastEmail');
    if (!mounted || lastEmail == null) {
      return;
    }

    setState(() {
      _emailController.text = lastEmail;
    });
  }

  void _startGreetingTicker() {
    _updateGreeting();
    _greetingTimer?.cancel();
    _greetingTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      _updateGreeting();
    });
  }

  void _updateGreeting() {
    final now = DateTime.now();
    final hour = now.hour;
    final nextGreeting = hour < 12
        ? 'Good morning'
        : hour < 18
            ? 'Good afternoon'
            : 'Good evening';
    if (!mounted) return;
    if (_greeting != nextGreeting) {
      setState(() => _greeting = nextGreeting);
    }
  }

  void _handleSubmit() {
    if (isSignUp) {
      _register();
    } else {
      _login();
    }
  }

  Future<void> _login() async {
    if (_emailController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty) {
      _showError('Please enter email and password');
      return;
    }

    setState(() => isLoading = true);

    try {
      // Authenticate with Firebase
      final credential =
          await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      // Also persist user in local storage for app logic
      Map<String, dynamic>? user = await UserService.authenticate(
        _emailController.text.trim(),
        _passwordController.text.trim(),
      );

      // If the user isn't in local storage yet, bootstrap one from Firebase data
      if (user == null) {
        final firebaseUser = credential.user;
        final email = firebaseUser?.email ?? _emailController.text.trim();
        final username =
            firebaseUser?.displayName?.trim().isNotEmpty == true
                ? firebaseUser!.displayName!.trim()
                : email.split('@').first;

        user = UserService.normalizeUser({
          'username': username,
          'displayName': firebaseUser?.displayName ?? username,
          'email': email,
          'avatar': firebaseUser?.photoURL ??
              'https://i.pravatar.cc/150?u=${firebaseUser?.uid ?? email}',
        });
        await UserService.setCurrentUser(user);
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('lastEmail', _emailController.text.trim());

      if (!mounted) {
        return;
      }

      setState(() => isLoading = false);
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );
    } on FirebaseAuthException catch (e) {
      setState(() => isLoading = false);
      if (e.code == 'user-not-found' || e.code == 'wrong-password') {
        _showError('Invalid email or password');
      } else {
        _showError('Login failed: ${e.message}');
      }
    } catch (_) {
      setState(() => isLoading = false);
      _showError('Login failed. Please try again.');
    }
  }

  Future<void> _register() async {
    if (_emailController.text.trim().isEmpty ||
        _passwordController.text.trim().isEmpty ||
        _usernameController.text.trim().isEmpty) {
      _showError('Please fill in all fields');
      return;
    }

    if (_passwordController.text.trim().length < 6) {
      _showError('Password must be at least 6 characters');
      return;
    }

    setState(() => isLoading = true);

    try {
      final credential =
          await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      // Save user info to Firestore
      await UserService.saveUserToFirestore({
        'username': _usernameController.text.trim(),
        'email': _emailController.text.trim(),
        'uid': credential.user?.uid,
        'avatar':
            'https://i.pravatar.cc/150?u=${_usernameController.text.trim()}',
        'bio': "Hello! I'm using SocialTok",
        'followers': <String>[],
        'following': <String>[],
      });

      // Also persist user in local storage for app logic
      await UserService.registerUser(
        username: _usernameController.text.trim(),
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('lastEmail', _emailController.text.trim());

      if (!mounted) {
        return;
      }

      setState(() {
        isLoading = false;
        isSignUp = false;
        _passwordController.clear();
        _usernameController.clear();
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Account created successfully! Please log in.'),
        ),
      );
    } on FirebaseAuthException catch (e) {
      setState(() => isLoading = false);
      if (e.code == 'email-already-in-use') {
        _showError('Email already registered');
      } else if (e.code == 'weak-password') {
        _showError('Password is too weak');
      } else {
        _showError('Registration failed: ${e.message}');
      }
    } catch (_) {
      setState(() => isLoading = false);
      _showError('Registration failed. Please try again.');
    }
  }

  Future<void> _handleForgotPassword() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showError('Enter your email first so we know which account to reset.');
      return;
    }

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Password reset link sent. Please check your email.'),
          backgroundColor: Colors.green,
        ),
      );
      return;
    } on FirebaseAuthException catch (e) {
      // Fall through to local reset for demo/local accounts if Firebase has no user.
      if (e.code != 'user-not-found') {
        _showError('Reset failed: ${e.message ?? e.code}');
        return;
      }
    }

    // Local/demo fallback: issue a temporary password stored in SharedPreferences.
    final temporaryPassword = await UserService.resetPassword(email);
    if (!mounted) return;
    if (temporaryPassword == null) {
      _showError('No account found for that email.');
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Password Reset (Local Account)'),
          content: Text(
            'Your temporary password is "$temporaryPassword". You can log in now and change it later.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('OK'),
            ),
          ],
        );
      },
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: SizedBox(
          width: 400,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 20),
                ShaderMask(
                  shaderCallback: (bounds) => const LinearGradient(
                    colors: [
                      Color(0xFF833AB4),
                      Color(0xFFFD1D1D),
                      Color(0xFFF77737),
                    ],
                  ).createShader(bounds),
                  child: const Text(
                    'SocialTok',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 36,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isSignUp
                      ? 'Create your account'
                      : (_greeting.isEmpty ? 'Welcome back!' : _greeting),
                  style: const TextStyle(color: Colors.grey, fontSize: 14),
                ),
                const SizedBox(height: 20),
                if (isSignUp)
                  Column(
                    children: [
                      TextField(
                        controller: _usernameController,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          filled: true,
                          fillColor: const Color(0xFF1F1F1F),
                          hintText: 'Username',
                          hintStyle: const TextStyle(color: Colors.grey),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(10),
                            borderSide: BorderSide.none,
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                        ),
                        onSubmitted: (_) => _handleSubmit(),
                      ),
                      const SizedBox(height: 10),
                    ],
                  ),
                TextField(
                  controller: _emailController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: const Color(0xFF1F1F1F),
                    hintText: 'Email',
                    hintStyle: const TextStyle(color: Colors.grey),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                  ),
                  onSubmitted: (_) => _handleSubmit(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: const Color(0xFF1F1F1F),
                    hintText: 'Password',
                    hintStyle: const TextStyle(color: Colors.grey),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                        color: Colors.grey,
                      ),
                      onPressed: () {
                        setState(() {
                          _obscurePassword = !_obscurePassword;
                        });
                      },
                    ),
                  ),
                  onSubmitted: (_) => _handleSubmit(),
                ),
                const SizedBox(height: 15),
                ElevatedButton(
                  onPressed: isLoading ? null : _handleSubmit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFD1D1D),
                    minimumSize: const Size(double.infinity, 45),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: isLoading
                      ? const SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            color: Colors.white,
                            strokeWidth: 2,
                          ),
                        )
                      : Text(
                          isSignUp ? 'SIGN UP' : 'LOGIN',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                ),
                const SizedBox(height: 10),
                if (!isSignUp)
                  TextButton(
                    onPressed: _handleForgotPassword,
                    child: const Text(
                      'Forgot password?',
                      style: TextStyle(color: Colors.white70, fontSize: 13),
                    ),
                  ),
                const SizedBox(height: 15),
                const SizedBox(height: 10),
                Wrap(
                  alignment: WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isSignUp
                          ? 'Already have an account? '
                          : "Don't have an account? ",
                      style: const TextStyle(color: Colors.grey, fontSize: 14),
                    ),
                    GestureDetector(
                      onTap: () {
                        setState(() {
                          isSignUp = !isSignUp;
                        });
                      },
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Text(
                          isSignUp ? 'Login' : 'Sign Up',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            decoration: TextDecoration.underline,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

}
