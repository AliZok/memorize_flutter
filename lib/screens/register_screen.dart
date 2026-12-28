// Register screen, ported from the web auth branch
// (AliZok/Memorize, branch `auth`: src/views/RegisterView.vue).
//
// Email confirmation is currently OFF in this Supabase project, so
// sign-up returns a session right away and the user lands straight in
// the app (no "check your email" step).
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/auth_service.dart';
import '../services/language_service.dart';
import '../theme/app_colors.dart';
import '../widgets/mobile_bottom_nav.dart';
import '../widgets/app_logo.dart';
import '../widgets/app_notice.dart';
import '../widgets/slide_routes.dart';
import 'bottom_nav_navigation.dart';
import 'login_screen.dart';
import '../widgets/fa_text.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _repeatController = TextEditingController();
  bool _showPassword = false;
  bool _showRepeatPassword = false;
  bool _loading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _repeatController.dispose();
    super.dispose();
  }

  Future<void> _handleRegister() async {
    setState(() => _errorMessage = null);
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final repeat = _repeatController.text;
    if (email.isEmpty || password.isEmpty || repeat.isEmpty) {
      setState(
        () => _errorMessage = S(
          context.read<LanguageService>().isFa,
        ).fillAllFields,
      );
      return;
    }
    if (password != repeat) {
      setState(
        () => _errorMessage = S(
          context.read<LanguageService>().isFa,
        ).passwordsDoNotMatch,
      );
      return;
    }
    if (password.length < 6) {
      setState(
        () => _errorMessage = S(
          context.read<LanguageService>().isFa,
        ).passwordTooShort,
      );
      return;
    }
    setState(() => _loading = true);
    try {
      // Loading first: let the progress bar paint before the API call.
      await WidgetsBinding.instance.endOfFrame;
      final res = await AuthService.signUp(email, password);
      if (!mounted) return;
      if (res.session != null) {
        // Email confirmation is off: the account is live immediately.
        Navigator.of(context).pop();
      } else {
        showAppNotice(
          context,
          message: S(
            context.read<LanguageService>().isFa,
          ).accountCreatedConfirm,
          icon: Icons.mark_email_read_outlined,
        );
        Navigator.of(
          context,
        ).pushReplacement(slideUpRoute(const LoginScreen()));
      }
    } catch (e) {
      setState(() => _errorMessage = _friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _friendlyError(Object e) {
    final s = S(context.read<LanguageService>().isFa);
    final msg = e.toString();
    if (msg.contains('already registered') || msg.contains('already exists')) {
      return s.emailAlreadyRegistered;
    }
    if (msg.contains('Password should be')) {
      return s.passwordTooShort;
    }
    return s.registerFailed;
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return Scaffold(
      // Bottom toolbar visible here too, same as login
      // (Ali, 26 Dec 2026); no big submit bar pinned at
      // the page bottom — register lives inside the form.
      bottomNavigationBar: MobileBottomNav(
        activeIndex: 4,
        isLoggedIn: context.watch<AuthProvider>().isLoggedIn,
        onTap: (index) =>
            handleAuthBottomNavTap(context, index, fromRegister: true),
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          // Same background as login/home (Ali, 28 Dec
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
                              // Exactly like login (Ali, 28 Dec
                              // 2026): transparent home logo +
                              // solid Memorize Me title.
                              AppLogo(
                                size: 128,
                                onTap: () => handleAuthBottomNavTap(
                                  context,
                                  0,
                                  fromRegister: true,
                                ),
                              ),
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
                                s.createAccount,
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
                              const SizedBox(height: 18),
                              TextField(
                                controller: _repeatController,
                                obscureText: !_showRepeatPassword,
                                decoration: InputDecoration(
                                  label: FaText(s.repeatPassword),
                                  prefixIcon: const Icon(
                                    Icons.lock_outline_rounded,
                                  ),
                                  suffixIcon: IconButton(
                                    icon: Icon(
                                      _showRepeatPassword
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                    ),
                                    onPressed: () => setState(
                                      () => _showRepeatPassword =
                                          !_showRepeatPassword,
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
                              SizedBox(
                                width: double.infinity,
                                height: 52,
                                child: ElevatedButton(
                                  onPressed: _loading ? null : _handleRegister,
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
                                      : FaText(s.register),
                                ),
                              ),
                              const SizedBox(height: 20),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  FaText(
                                    s.haveAccount,
                                    style: TextStyle(color: Color(0xFF5C6B8A)),
                                  ),
                                  GestureDetector(
                                    onTap: () {
                                      Navigator.of(context).pushReplacement(
                                        slideUpRoute(const LoginScreen()),
                                      );
                                    },
                                    child: FaText(
                                      s.login,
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
