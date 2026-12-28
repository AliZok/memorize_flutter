// Log In screen, ported from the web auth branch
// (AliZok/Memorize, branch `auth`: src/views/LoginView.vue).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../providers/auth_provider.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/app_logo.dart';
import '../widgets/google_sign_in_button.dart';
import 'bottom_nav_navigation.dart';
import 'register_screen.dart';
import '../widgets/fa_text.dart';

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
      setState(
        () => _errorMessage = S(
          context.read<LanguageService>().isFa,
        ).fillEmailPassword,
      );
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
          _errorMessage = S(
            context.read<LanguageService>().isFa,
          ).googleLoginFailed;
        });
      }
      // On success the browser takes over; initState's listener pops
      // this screen when the deep link brings the session back.
    } catch (e) {
      if (mounted) {
        setState(() {
          _googleLoading = false;
          _errorMessage = S(
            context.read<LanguageService>().isFa,
          ).googleLoginFailed;
        });
      }
    }
  }

  String _friendlyError(Object e) {
    final s = S(context.read<LanguageService>().isFa);
    final msg = e.toString();
    if (msg.contains('Invalid login credentials')) {
      return s.wrongEmailPassword;
    }
    if (msg.contains('Email not confirmed')) {
      return s.confirmEmailFirst;
    }
    return s.loginFailed;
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
              // One screen, never scrolls (Ali, 28 Dec
              // 2026): the card scales down to fit, also
              // when the keyboard opens.
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: SizedBox(
                        width: 380,
                        child: Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 380),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 20,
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
                              // Same transparent logo as the
                              // home page, no white box (Ali,
                              // 28 Dec 2026).
                              const AppLogo(size: 128),
                              const SizedBox(height: 6),
                              // Solid navy title, no gradient
                              // (Ali, 28 Dec 2026).
                              const Directionality(
                                textDirection: TextDirection.ltr,
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: FaText(
                                    'Memorize Me',
                                    style: TextStyle(
                                      color: Color(0xFF123A63),
                                      fontSize: 44,
                                      fontWeight: FontWeight.w900,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              FaText(
                                s.welcomeBack,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF123A63),
                                ),
                              ),
                              const SizedBox(height: 18),
                              TextField(
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                decoration: InputDecoration(
                                  label: FaText(s.email),
                                  prefixIcon: const Icon(Icons.email_outlined),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 18),
                              TextField(
                                controller: _passwordController,
                                obscureText: !_showPassword,
                                decoration: InputDecoration(
                                  label: FaText(s.password),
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
                                  child: FaText(
                                    _errorMessage!,
                                    style: const TextStyle(
                                      color: Color(0xFFC62828),
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(height: 18),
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
                                      : FaText(s.login),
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
                                    child: FaText(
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
                                showPersianLabel: true,
                              ),
                              const SizedBox(height: 20),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  FaText(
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
                                    child: FaText(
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
                    ),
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
