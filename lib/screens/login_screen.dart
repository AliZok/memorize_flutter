// Log In screen, ported from the web auth branch
// (AliZok/Memorize, branch `auth`: src/views/LoginView.vue).
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers/auth_provider.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/logo_data.dart';
import '../widgets/google_sign_in_button.dart';
import 'bottom_nav_navigation.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _showPassword = false;
  bool _loading = false;
  bool _googleLoading = false;
  String? _errorMessage;
  StreamSubscription<AuthState>? _authSub;

  @override
  void initState() {
    super.initState();
    // Google sign-in finishes in the browser and returns via deep link;
    // when the session lands, leave the login screen like email login.
    _authSub = AuthService.authStateChanges.listen((state) {
      if (state.event == AuthChangeEvent.signedIn &&
          _googleLoading &&
          mounted &&
          Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    setState(() => _errorMessage = null);
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _errorMessage = 'Please fill in email and password.');
      return;
    }
    setState(() => _loading = true);
    try {
      // Loading first: let the progress bar paint before the API call.
      await WidgetsBinding.instance.endOfFrame;
      await AuthService.signIn(email, password);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _errorMessage = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _handleGoogleLogin() async {
    setState(() {
      _errorMessage = null;
      _googleLoading = true;
    });
    try {
      await WidgetsBinding.instance.endOfFrame;
      final launched = await AuthService.signInWithGoogle();
      if (!launched && mounted) {
        setState(() {
          _googleLoading = false;
          _errorMessage = 'ورود با گوگل انجام نشد.';
        });
      }
      // On success the browser takes over; initState's listener pops
      // this screen when the deep link brings the session back.
    } catch (e) {
      if (mounted) {
        setState(() {
          _googleLoading = false;
          _errorMessage = 'ورود با گوگل انجام نشد.';
        });
      }
    }
  }

  static String _friendlyError(Object e) {
    final msg = e.toString();
    if (msg.contains('Invalid login credentials')) {
      return 'Wrong email or password.';
    }
    if (msg.contains('Email not confirmed')) {
      return 'Please confirm your email first, then log in.';
    }
    return 'Failed to log in. Check your connection and try again.';
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      // Bottom toolbar visible on login too (Ali, 26 Dec
      // 2026); logged out its last button is Login. No big
      // submit bar pinned at the page bottom (Ali, 26 Dec
      // 2026) — login lives inside the form.
      bottomNavigationBar: MobileBottomNav(
        activeIndex: 4,
        isLoggedIn: context.watch<AuthProvider>().isLoggedIn,
        onTap: (index) => handleAuthBottomNavTap(context, index),
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          // Same background as the home page (Ali, 27 Dec
          // 2026): mint -> sky theme gradient.
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppColors.primary,
              AppColors.secondary,
              AppColors.secondary,
            ],
          ),
        ),
        child: SafeArea(
          bottom: true,
          child: Column(
            children: [
              Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  icon: const Icon(Icons.arrow_back, color: Color(0xFF123A63)),
                  onPressed: () => Navigator.of(context).maybePop(),
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  child: Column(
                    children: [
                      Center(
                        child: Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 380),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 28,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.88),
                            borderRadius: BorderRadius.circular(32),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x551173C6),
                                blurRadius: 36,
                                offset: Offset(0, 18),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              // Logo + Memorize Me title exactly
                              // like the home welcome (Ali, 27
                              // Dec 2026). Multiply blend drops
                              // the logo's white background into
                              // the white card.
                              Image.memory(
                                base64Decode(memorizeLogoBase64),
                                width: 176,
                                height: 176,
                                fit: BoxFit.contain,
                                color: Colors.white,
                                colorBlendMode: BlendMode.multiply,
                              ),
                              const SizedBox(height: 6),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: ShaderMask(
                                    shaderCallback: (bounds) =>
                                        const LinearGradient(
                                          colors: [
                                            Color(0xFF1173C6),
                                            Color(0xFF86D4F8),
                                            Color(0xFFF5C518),
                                          ],
                                        ).createShader(bounds),
                                    child: const Text(
                                      'Memorize Me',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 44,
                                        fontWeight: FontWeight.w900,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                s.welcomeBack,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF123A63),
                                ),
                              ),
                              const SizedBox(height: 28),
                              TextField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                decoration: InputDecoration(
                                  labelText: s.email,
                                  prefixIcon: const Icon(Icons.email_outlined),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 18),
                              TextField(
                                controller: _passwordController,
                                obscureText: !_showPassword,
                                decoration: InputDecoration(
                                  labelText: s.password,
                                  prefixIcon: const Icon(Icons.lock_outlined),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _showPassword
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                    ),
                                    onPressed: () => setState(
                                      () => _showPassword = !_showPassword,
                                    ),
                                  ),
                                  border: const OutlineInputBorder(),
                                ),
                              ),
                              if (_errorMessage != null) ...[
                                const SizedBox(height: 18),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFDECEA),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    _errorMessage!,
                                    style: const TextStyle(
                                      color: Color(0xFFC62828),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 24),
                              // Email login: normal button inside
                              // the form, not pinned at the page
                              // bottom (Ali, 26 Dec 2026).
                              SizedBox(
                                width: double.infinity,
                                height: 52,
                                child: ElevatedButton(
                                  onPressed: _loading ? null : _handleLogin,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: const Color(0xFF8ADAF0),
                                    foregroundColor: const Color(0xFF374F96),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(7),
                                    ),
                                    textStyle: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  child: _loading
                                      ? const SizedBox(
                                          width: 24,
                                          height: 24,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.5,
                                            color: Color(0xFF374F96),
                                          ),
                                        )
                                      : Text(s.login),
                                ),
                              ),
                              const SizedBox(height: 20),
                              Row(
                                children: [
                                  const Expanded(child: Divider()),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: Text(
                                      s.or,
                                      style: TextStyle(
                                        color: Color(0xFF5C6B8A),
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                  const Expanded(child: Divider()),
                                ],
                              ),
                              const SizedBox(height: 16),
                              // Google: just the G icon button;
                              // small Persian label under it when
                              // the UI is Persian (Ali, 26 Dec 2026).
                              GoogleSignInButton(
                                onPressed: (_loading || _googleLoading)
                                    ? null
                                    : _handleGoogleLogin,
                                loading: _googleLoading,
                                showPersianLabel: s.fa,
                              ),
                              const SizedBox(height: 20),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    s.noAccount,
                                    style: TextStyle(color: Color(0xFF5C6B8A)),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      Navigator.of(context).pushReplacement(
                                        MaterialPageRoute(
                                          builder: (_) =>
                                              const RegisterScreen(),
                                        ),
                                      );
                                    },
                                    child: Text(
                                      s.register,
                                      style: TextStyle(
                                        color: Color(0xFF2A84CA),
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
