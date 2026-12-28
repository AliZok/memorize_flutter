import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'fa_text.dart';

/// The app's notification / snackbar (Ali, 21 Dec 2026), in the
/// site theme so it matches the web: teal/green-blue body
/// (#3988b6 deepening to teal), the lists-wrapper sky #86d4f8 as
/// the border, icon badge and action button, square 7px corners,
/// readable white text, and NO progress bar (Ali's standing rule).
///
/// Every notification goes through here — the provider action
/// toast, the guest login prompt, and plain error snackbars — so
/// they can never drift apart again.
SnackBar appNoticeSnackBar({
  required String message,
  Widget? leading,
  IconData icon = Icons.notifications_active_outlined,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 3),
}) {
  return SnackBar(
    // The decorated container below IS the notification; the
    // SnackBar itself stays invisible around it.
    backgroundColor: Colors.transparent,
    elevation: 0,
    behavior: SnackBarBehavior.floating,
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    padding: EdgeInsets.zero,
    duration: duration,
    content: Builder(
      builder: (context) {
        return Container(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppColors.noticeTeal, AppColors.noticeTealDeep],
            ),
            borderRadius: BorderRadius.circular(7),
            border: Border.all(color: AppColors.secondary, width: 1.5),
            boxShadow: const [
              BoxShadow(
                color: Colors.black38,
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              if (leading != null)
                leading
              else
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.secondary,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Icon(icon, color: AppColors.navyDeep, size: 20),
                ),
              const SizedBox(width: 10),
              Expanded(
                child: FaText(
                  message,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.45,
                  ),
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(width: 10),
                Material(
                  color: AppColors.secondary,
                  borderRadius: BorderRadius.circular(7),
                  child: InkWell(
                    onTap: () {
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      onAction();
                    },
                    borderRadius: BorderRadius.circular(7),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 9,
                      ),
                      child: FaText(
                        actionLabel,
                        style: const TextStyle(
                          color: AppColors.navyDeep,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    ),
  );
}

/// Shows [appNoticeSnackBar], replacing any notification already
/// on screen.
void showAppNotice(
  BuildContext context, {
  required String message,
  Widget? leading,
  IconData icon = Icons.notifications_active_outlined,
  String? actionLabel,
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 3),
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    appNoticeSnackBar(
      message: message,
      leading: leading,
      icon: icon,
      actionLabel: actionLabel,
      onAction: onAction,
      duration: duration,
    ),
  );
}
