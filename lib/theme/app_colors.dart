import 'package:flutter/material.dart';

class AppColors {
  static const Color loadingStart = Color(0xFF0B307B);
  static const Color loadingEnd = Color(0xFF2A84CA);

  static const Color primary = Color(0xFFCFFFEB);
  static const Color secondary = Color(0xFF86D4F8);
  static const Color accent = Color(0xFFCDDC39);
  static const Color text2 = Color(0xFF1173C6);
  static const Color navy = Color(0xFF180669);
  static const Color navyDeep = Color(0xFF122382);

  // Stage behind the full-screen phrase image. The web has no background
  // color set (plain white body), so the letterbox bars around a
  // `contain` image are white there — match it instead of the old dark stage.
  static const Color stageBg = Color(0xFFFFFFFF);
  static const Color titleText = Color(0xFFD5FBFE);
  static const Color titleBg = Color(0xAD111B1F);
  static const Color arrow = Color(0xFF6CD4E7);
  static const Color sideBtn = Color(0x38424242);
  static const Color playGreenBg = Color(0x4F6B9140);
  static const Color playGreenIcon = Color(0xDCACF229);
  static const Color grayIcon = Color(0xFF989898);
  static const Color lime = Color(0xFFC6FF50);
  static const Color searchField = Color(0xFFB9F3FF);
  static const Color closePink = Color(0x2BEC55A5);
  static const Color addPlaylist = Color(0xFF8DEDFF);
  static const Color cardTint = Color(0x26081153);
  // Web checked category-playlist colour #82f2ff (30 Dec 2026).
  static const Color checkOn = Color(0xFF82F2FF);
  static const Color saveBtn = Color(0xFF8ADAF0);

  // Playlists page identity (Ali, 25 Dec 2026): a Lime Fresh
  // pale lime -> lime -> accent lime wash, unlike the sky
  // `secondary` behind Categories/words, so the user knows at
  // a glance which page they are on. Same three stops and the
  // same translucent white panel on mobile web.
  static const Color playlistBgStart = Color(0xFFF0FFD6);
  static const Color playlistBgMid = Color(0xFFD4F79A);
  static const Color playlistBgEnd = Color(0xFFCDDC39);
  static const Color playlistPanel = Color(0x61FFFFFF);

  // Notification/snackbar teal (Ali, 21 Dec 2026): green-blue
  // #3988b6 deepening to teal, with the lists-wrapper sky
  // `secondary` (#86d4f8) as its border/badge/action colour,
  // matching the web notification.
  static const Color noticeTeal = Color(0xFF3988B6);
  static const Color noticeTealDeep = Color(0xFF1F6E8C);
}
