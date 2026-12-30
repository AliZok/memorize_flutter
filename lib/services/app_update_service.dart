import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../theme/app_colors.dart';
import 'language_service.dart';
import 'local_storage_service.dart';

/// In-app update alert (Ali, 30 Dec 2026).
///
/// On launch the app quietly reads
/// https://memorize-me.ir/app-version.json (a static file in
/// the web repo, `public/app-version.json`) and compares its
/// own build number with it:
/// - newer build available -> a clean bilingual alert with a
///   Download button opening `downloadUrl`;
/// - own build below `minSupportedBuild` -> the same alert,
///   but forced: no Later button and it cannot be dismissed
///   until the user updates.
/// Offline or any error: fail silently, never block the app.
/// A dismissed optional update is remembered in Hive and not
/// shown again for that build.
///
/// Release steps are documented in `public/app-version.json`'s
/// companion note in the web repo and in the commit message:
/// bump `version:` in pubspec.yaml, upload the new APK, then
/// update latestVersion/latestBuild/downloadUrl in the JSON.
class AppUpdateService {
  static const String _versionUrl =
      'https://memorize-me.ir/app-version.json';
  static const String _dismissedKey = 'dismissed_update_build';
  static bool _checked = false;

  /// Call once after the first frame. Non-blocking: the home
  /// screen is already on screen while this runs.
  static Future<void> checkOnLaunch(BuildContext context) async {
    if (_checked) return;
    _checked = true;
    try {
      final info = await PackageInfo.fromPlatform();
      final currentBuild = int.tryParse(info.buildNumber) ?? 0;

      final client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 6);
      try {
        final request = await client
            .getUrl(Uri.parse(_versionUrl))
            .timeout(const Duration(seconds: 6));
        final response =
            await request.close().timeout(const Duration(seconds: 6));
        if (response.statusCode != 200) return;
        final body = await response
            .transform(utf8.decoder)
            .join()
            .timeout(const Duration(seconds: 6));
        final data = jsonDecode(body);
        if (data is! Map<String, dynamic>) return;

        final latestBuild = (data['latestBuild'] as num?)?.toInt() ?? 0;
        final minSupportedBuild =
            (data['minSupportedBuild'] as num?)?.toInt() ?? 0;
        final latestVersion = '${data['latestVersion'] ?? ''}';
        final downloadUrl = '${data['downloadUrl'] ?? ''}';
        if (latestBuild <= currentBuild || downloadUrl.isEmpty) return;

        final forced = currentBuild < minSupportedBuild;
        if (!forced) {
          final dismissed =
              LocalStorageService.getSetting(_dismissedKey, defaultValue: 0);
          if (dismissed is num && dismissed.toInt() >= latestBuild) return;
        }

        if (!context.mounted) return;
        final fa = context.read<LanguageService>().isFa;
        final notes = fa
            ? '${data['notesFa'] ?? ''}'
            : '${data['notesEn'] ?? ''}';

        await showDialog<void>(
          context: context,
          barrierDismissible: !forced,
          builder: (dialogContext) => PopScope(
            canPop: !forced,
            child: AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              backgroundColor: Colors.white,
              title: Directionality(
                textDirection: fa ? TextDirection.rtl : TextDirection.ltr,
                child: Text(
                  S(fa).updateTitle,
                  textAlign: fa ? TextAlign.right : TextAlign.left,
                  style: const TextStyle(
                    fontFamily: 'Vazirmatn',
                    fontWeight: FontWeight.w700,
                    color: AppColors.noticeTealDeep,
                  ),
                ),
              ),
              content: Directionality(
                textDirection: fa ? TextDirection.rtl : TextDirection.ltr,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      forced
                          ? S(fa).updateRequiredBody(latestVersion)
                          : S(fa).updateBody(latestVersion),
                      textAlign: fa ? TextAlign.right : TextAlign.left,
                      style: const TextStyle(fontFamily: 'Vazirmatn'),
                    ),
                    if (notes.trim().isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        notes.trim(),
                        textAlign: fa ? TextAlign.right : TextAlign.left,
                        style: const TextStyle(fontFamily: 'Vazirmatn'),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                if (!forced)
                  TextButton(
                    onPressed: () async {
                      await LocalStorageService.saveSetting(
                        _dismissedKey,
                        latestBuild,
                      );
                      if (dialogContext.mounted) {
                        Navigator.of(dialogContext).pop();
                      }
                    },
                    child: Text(
                      S(fa).updateLater,
                      style: const TextStyle(
                        fontFamily: 'Vazirmatn',
                        color: AppColors.text2,
                      ),
                    ),
                  ),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.noticeTeal,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () async {
                    final uri = Uri.tryParse(downloadUrl);
                    if (uri != null) {
                      await launchUrl(
                        uri,
                        mode: LaunchMode.externalApplication,
                      );
                    }
                    if (!forced && dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                  },
                  child: Text(
                    S(fa).updateDownload,
                    style: const TextStyle(fontFamily: 'Vazirmatn'),
                  ),
                ),
              ],
            ),
          ),
        );
      } finally {
        client.close(force: true);
      }
    } catch (_) {
      // Offline or bad data: stay silent, never block the app.
    }
  }
}
