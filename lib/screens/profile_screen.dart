import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

// Learner profile placeholder, mirroring the web /profile page
// (plain page, «پروفایل کاربر») until Ali builds it properly.
// No admin functionality lives in the app — admin stays web-only.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: AppColors.secondary,
        foregroundColor: AppColors.navy,
        elevation: 0,
        title: const Text('پروفایل کاربر'),
      ),
      body: const Center(
        child: Text(
          'پروفایل کاربر',
          style: TextStyle(fontSize: 20, color: AppColors.navy),
        ),
      ),
    );
  }
}
