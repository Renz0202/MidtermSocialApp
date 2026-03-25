import 'package:flutter/material.dart';

class AppTheme {
  static const Color primaryColor = Color(0xFF833AB4);
  static const Color tiktokBlack = Color(0xFF000000);
  static const Color tiktokCyan = Color(0xFF00F2EA);
  static const Color tiktokPink = Color(0xFFFF0050);
  static const Color white = Colors.white;

  static ThemeData get darkTheme {
    return ThemeData(
      primarySwatch: Colors.purple,
      scaffoldBackgroundColor: tiktokBlack,
      appBarTheme: const AppBarTheme(
        backgroundColor: Colors.black,
        elevation: 0,
        titleTextStyle: TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.bold
        ),
        iconTheme: IconThemeData(color: Colors.white),
      ),
      bottomNavigationBarTheme: const BottomNavigationBarThemeData(
        backgroundColor: Colors.black,
        selectedItemColor: Colors.white,
        unselectedItemColor: Colors.grey,
      ),
    );
  }
}