import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'providers/app_provider.dart';
import 'providers/auth_provider.dart';
import 'services/local_storage_service.dart';
import 'services/meanings_service.dart';
import 'services/memorize_audio_handler.dart';
import 'services/supabase_service.dart';
import 'screens/landing_screen.dart';
import 'theme/app_colors.dart';
import 'widgets/logo_data.dart';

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
  await session.configure(const AudioSessionConfiguration(
    avAudioSessionCategory: AVAudioSessionCategory.playback,
    avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.none,
    avAudioSessionMode: AVAudioSessionMode.spokenAudio,
    avAudioSessionRouteSharingPolicy: AVAudioSessionRouteSharingPolicy.defaultPolicy,
    avAudioSessionSetActiveOptions: AVAudioSessionSetActiveOptions.none,
    androidAudioAttributes: AndroidAudioAttributes(
      contentType: AndroidAudioContentType.speech,
      usage: AndroidAudioUsage.media,
    ),
    androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
    androidWillPauseWhenDucked: false,
  ));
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
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => AppProvider()),
      ],
      child: const MemorizeApp(),
    ),
  );
}

final _navigatorKey = GlobalKey<NavigatorState>();
final _currentRouteName = ValueNotifier<String?>('home');

class _HomeLogoRouteObserver extends NavigatorObserver {
  void _set(Route<dynamic>? route) { _currentRouteName.value = route?.settings.name; }
  @override void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(route);
  @override void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) => _set(newRoute);
  @override void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(previousRoute);
  @override void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _set(previousRoute);
}

class MemorizeApp extends StatelessWidget {
  const MemorizeApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      navigatorObservers: [_HomeLogoRouteObserver()],
      title: 'Memorize',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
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
      home: const LandingScreen(),
      // Site logo (Ali, 24 Dec 2026): visible on every screen except
      // home itself; tapping it returns to the home page.
      builder: (context, child) => Stack(children: [
        if (child != null) child,
        ValueListenableBuilder<String?>(
          valueListenable: _currentRouteName,
          builder: (context, routeName, _) {
            if (routeName == 'home' || routeName == '/') return const SizedBox.shrink();
            return Positioned(
              left: 0, right: 0,
              bottom: MediaQuery.of(context).padding.bottom + 14,
              child: Center(child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _navigatorKey.currentState?.pushAndRemoveUntil(
                    MaterialPageRoute(settings: const RouteSettings(name: 'home'), builder: (_) => const LandingScreen()),
                    (_) => false,
                  ),
                  child: Container(
                    width: 48, height: 48,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white, width: 2),
                      boxShadow: const [BoxShadow(color: Color(0x731173C6), blurRadius: 18, offset: Offset(0, 8))],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.memory(base64Decode(memorizeLogoBase64), fit: BoxFit.cover, semanticLabel: 'Memorize Me home'),
                    ),
                  ),
                ),
              )),
            );
          },
        ),
      ]),
    );
  }
}
