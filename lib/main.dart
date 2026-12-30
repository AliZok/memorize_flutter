import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';

import 'providers/app_provider.dart';
import 'providers/auth_provider.dart';
import 'services/app_update_service.dart';
import 'services/language_service.dart';
import 'services/local_storage_service.dart';
import 'services/meanings_service.dart';
import 'services/memorize_audio_handler.dart';
import 'services/supabase_service.dart';
import 'screens/landing_screen.dart';
import 'theme/app_colors.dart';
import 'widgets/restart_widget.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AudioService.init(
    builder: () => MemorizeAudioHandler(),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.example.memorize.audio',
      androidNotificationChannelName: 'Memorize Playback',
      androidNotificationChannelDescription: 'Phrase audio playback',
      androidStopForegroundOnPause: true,
      androidNotificationOngoing: true,
      androidNotificationIcon: 'mipmap/ic_launcher',
      notificationColor: Color(0xFF0B307B),
    ),
  );

  final session = await AudioSession.instance;
  await session.configure(
    const AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playback,
      avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.none,
      avAudioSessionMode: AVAudioSessionMode.spokenAudio,
      avAudioSessionRouteSharingPolicy:
          AVAudioSessionRouteSharingPolicy.defaultPolicy,
      avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.none,
      androidAudioAttributes: AndroidAudioAttributes(
        contentType: AndroidAudioContentType.speech,
        usage: AndroidAudioUsage.media,
      ),
      androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
      androidWillPauseWhenDucked: false,
    ),
  );
  await session.setActive(true);

  await LocalStorageService.init();

  // Persian meanings for card backs: parse the bundled asset once,
  // in the background, so the first card flip is instant.
  unawaited(MeaningsService.instance.load());

  await Supabase.initialize(
    url: SupabaseService.apiUrl,
    anonKey: SupabaseService.apiKey,
  );

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: AppColors.stageBg,
      // The stage is white like the web, so the system icons must be dark.
      systemNavigationBarIconBrightness: Brightness.dark,
      statusBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(
    // RestartWidget: swipe down on home restarts the app from
    // the beginning (Ali, 25 Dec 2026).
    RestartWidget(
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => AuthProvider()),
          ChangeNotifierProvider(create: (_) => AppProvider()),
          ChangeNotifierProvider(create: (_) => LanguageService()),
        ],
        child: const MemorizeApp(),
      ),
    ),
  );
}

class MemorizeApp extends StatelessWidget {
  const MemorizeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      // Layout NEVER flips (Ali, 26 Dec 2026): buttons and
      // items stay in their original LTR positions in both
      // text languages. Only a Persian sentence itself is
      // right-aligned, scoped to that text widget; where the
      // text is not Persian, everything is LTR/left-aligned.
      builder: (context, child) => Directionality(
        textDirection: TextDirection.ltr,
        // App font (Ali, 27 Dec 2026): Vazirmatn only,
        // bundled in assets/fonts (SIL OFL 1.1).
        child: DefaultTextStyle.merge(
          style: const TextStyle(fontFamily: 'Vazirmatn'),
          child: child ?? const SizedBox.shrink(),
        ),
      ),
      title: 'Memorize',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: 'Vazirmatn',
        // Match the web Vuetify theme (src/main.js): primary #cfffeb mint,
        // secondary #86d4f8 sky, accent #cddc39 lime, text blue #1173c6.
        // primary is the action blue; the mint/sky/lime surfaces are used
        // directly via AppColors throughout the app.
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF86D4F8),
          primary: const Color(0xFF1173C6),
          secondary: const Color(0xFF86D4F8),
          tertiary: const Color(0xFFCDDC39),
        ),
        scaffoldBackgroundColor: AppColors.stageBg,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          foregroundColor: Colors.white,
        ),
      ),
      home: const _UpdateCheckGate(child: LandingScreen()),
    );
  }
}

/// Runs the quiet update check once, after the first frame is
/// on screen, so it never delays or blocks opening the app
/// (Ali, 30 Dec 2026).
class _UpdateCheckGate extends StatefulWidget {
  const _UpdateCheckGate({required this.child});
  final Widget child;

  @override
  State<_UpdateCheckGate> createState() => _UpdateCheckGateState();
}

class _UpdateCheckGateState extends State<_UpdateCheckGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppUpdateService.checkOnLaunch(context);
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
