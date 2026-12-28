import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'local_storage_service.dart';

/// Language settings (Ali, 26 Dec 2026).
///
/// Two separate settings:
/// 1. UI language — the language of the app's own texts.
///    فارسی / English now, default فارسی. Layout stays LTR
///    in both (Ali, 26 Dec 2026): only Persian sentences
///    themselves are right-aligned.
/// 2. Native -> learning pair — who the app is for. Only
///    فارسی-انگلیسی (a Persian speaker learning English)
///    exists now; more pairs come later. This is NOT the
///    UI language and does not swap voices yet.
class LanguageService extends ChangeNotifier {
  LanguageService() {
    _uiLanguage = LocalStorageService.getSetting(
      'ui_language',
      defaultValue: 'fa',
    ) as String;
    if (_uiLanguage != 'fa' && _uiLanguage != 'en') _uiLanguage = 'fa';
    _pair = LocalStorageService.getSetting(
      'language_pair',
      defaultValue: 'fa-en',
    ) as String;
    if (_pair != 'fa-en') _pair = 'fa-en';
  }

  String _uiLanguage = 'fa';
  String _pair = 'fa-en';

  String get uiLanguage => _uiLanguage;
  String get pair => _pair;
  bool get isFa => _uiLanguage == 'fa';
  // Layout direction is always LTR; it never flips items.
  TextDirection get direction => TextDirection.ltr;

  Future<void> setUiLanguage(String value) async {
    if (value != 'fa' && value != 'en') return;
    _uiLanguage = value;
    notifyListeners();
    await LocalStorageService.saveSetting('ui_language', value);
  }

  Future<void> setPair(String value) async {
    // Only fa-en exists for now; future pairs land here.
    if (value != 'fa-en') return;
    _pair = value;
    notifyListeners();
    await LocalStorageService.saveSetting('language_pair', value);
  }
}

/// Button/label strings for the screens Ali named. Learning
/// content (the English phrases themselves) is not UI text
/// and stays as it is.
class S {
  S(this.fa);
  final bool fa;

  static S of(BuildContext context) => S(context.watch<LanguageService>().isFa);

  /// Alignment for a sentence in the UI language: Persian
  /// sentences right-aligned, English left-aligned. Buttons
  /// and layout items never move (Ali, 26 Dec 2026).
  TextAlign get align => fa ? TextAlign.right : TextAlign.left;

  String get home => fa ? 'خانه' : 'Home';
  // Ali, 26 Dec 2026: the Categories button is Phrases / عبارات.
  String get phrases => fa ? 'عبارات' : 'Phrases';
  String get searchPhrase => fa ? 'جستجوی عبارت...' : 'Search Phrase';
  String get phrase => fa ? 'عبارت' : 'Phrase';
  String get sentence => fa ? 'جمله' : 'Sentence';
  String get playlists => fa ? 'پلی‌لیست‌ها' : 'Playlists';
  String get quiz => fa ? 'آزمون' : 'Quiz';
  String get profile => fa ? 'پروفایل' : 'Profile';
  String get start => fa ? 'شروع' : 'Start';
  String get viewPhrases => fa ? 'دیدن عبارات' : 'View phrases';
  // Oxford emphasis on the home phrases tile (Ali, 28 Dec 2026).
  String get oxfordWords => fa ? '۵۰۰۰ لغت آکسفورد' : '5000 Oxford words';
  String get headline =>
      fa ? 'راحت و سریع به یاد بسپار...' : 'Remember easily and quickly...';
  String get preparingPlaylist =>
      fa ? 'در حال آماده‌سازی پلی‌لیست...' : 'Preparing playlist...';
  String activePlaylist(String title) =>
      fa ? 'پلی‌لیست فعال: $title' : 'Active playlist: $title';
  String get readyToStart => fa ? 'آماده‌ی شروع' : 'Ready to start';
  String get startQuiz => fa ? 'شروع آزمون' : 'Start Quiz';
  // Quiz methods (Ali, 28 Dec 2026): picture or dictation.
  String get pictureQuiz => fa ? 'عکس' : 'Picture';
  String get dictationQuiz => fa ? 'دیکته' : 'Dictation';
  String get dictationHint =>
      fa ? 'حروف کلمه رو تایپ کن' : 'Type the letters of the word';
  String get allPhrases => fa ? 'همه‌ی عبارات' : 'All phrases';
  String level(String l) => fa ? 'سطح $l' : 'Level $l';
  String get comingSoon => fa ? 'به‌زودی' : 'Coming soon';
  String playlistLabel(String t) => fa ? 'پلی‌لیست: $t' : 'Playlist: $t';
  String get loadingQuiz => fa ? 'در حال آماده‌سازی آزمون...' : 'Loading quiz…';
  String poolInfo(int n, int due, int streak) => fa
      ? '$n عبارت عکس‌دار در این بخش.'
            '${due > 0 ? ' $due تا برای مرور آماده‌ست.' : ''}'
            '${streak > 0 ? ' روزهای پشت سر هم: $streak روز.' : ''}'
      : '$n phrases with pictures in this scope.'
            '${due > 0 ? ' $due due for review.' : ''}'
            '${streak > 0 ? ' Your daily streak: $streak days.' : ''}';
  String get needFour => fa
      ? 'برای شروع آزمون حداقل ۴ عبارت عکس‌دار لازمه.'
      : 'At least 4 phrases with pictures are needed to start a quiz.';
  String get login => fa ? 'ورود' : 'Log In';
  String get register => fa ? 'ثبت‌نام' : 'Register';
  String get logout => fa ? 'خروج' : 'Log out';
  String get myProfile => fa ? 'پروفایل من' : 'My profile';
  String get loadingProfile =>
      fa ? 'در حال آماده‌سازی پروفایل...' : 'Loading your profile…';
  String get signedIn => fa ? 'وارد شده‌ای' : 'SIGNED IN';
  String get learner => fa ? 'زبان‌آموز' : 'Learner';
  String memberSince(String d) => fa ? 'عضو از $d' : 'Member since $d';
  String get wordsInPlaylists =>
      fa ? 'کلمه در پلی‌لیست‌ها' : 'Words in playlists';
  String get repeatSettings =>
      fa ? 'تنظیم تکرار شخصی' : 'Personal repeat settings';
  String get dayStreak => fa ? 'روز پشت سر هم' : 'Day streak';
  String get practiced =>
      fa ? 'کلمه‌ی تمرین‌شده در آزمون' : 'Words practiced in quiz';
  String get learned => fa ? 'کلمه‌ی یادگرفته‌شده' : 'Learned words';
  String get dueReview => fa ? 'آماده‌ی مرور' : 'Due for review';
  String get currentLevel => fa ? 'سطح فعلی' : 'Current level';
  String get yourLevel => fa ? 'سطح تو' : 'Your level';
  String get yourLevelSub => fa
      ? 'سطحی رو انتخاب کن که توی لیست دسته‌ها نشون داده می‌شه.'
      : 'Choose the level shown in the category list.';
  String get yourPlaylists => fa ? 'پلی‌لیست‌های تو' : 'Your playlists';
  String get noPlaylists => fa
      ? 'هنوز پلی‌لیستی نداری. پنل پلی‌لیست رو باز کن و اولیش رو بساز.'
      : 'No playlists yet. Open the playlist panel and create your first one.';
  String wordsCount(int n) => fa ? '$n کلمه' : '$n words';
  String get uiLanguageTitle => fa ? 'زبان نوشته‌ها' : 'Text language';
  String get uiLanguageSub => fa
      ? 'زبان دکمه‌ها و نوشته‌های خود اپ.'
      : 'Language of the app buttons and texts.';
  String get pairTitle =>
      fa ? 'زبان مادری و زبان یادگیری' : 'Native and learning language';
  // Profile pair rows (Ali, 28 Dec 2026): just show the two
  // languages, no explanatory sentences.
  String get nativeLanguage => fa ? 'زبان مادری' : 'Native language';
  String get learningLanguage => fa ? 'زبان یادگیری' : 'Learning language';
  String get persian => fa ? 'فارسی' : 'Persian';
  String get english => fa ? 'انگلیسی' : 'English';
  // Formal login-required notice (Ali, 28 Dec 2026).
  String get loginRequired => fa
      ? 'برای ادامه، لطفاً وارد حساب کاربری خود شوید.'
      : 'Please sign in to your account to continue.';
  String get welcomeBack => fa
      ? 'خوش برگشتی، برای ادامه وارد شو'
      : 'Welcome back, log in to continue';
  String get createAccount =>
      fa ? 'برای شروع یه حساب بساز' : 'Create an account to get started';
  String get email => fa ? 'ایمیل' : 'Email';
  String get password => fa ? 'رمز عبور' : 'Password';
  String get repeatPassword => fa ? 'تکرار رمز عبور' : 'Repeat Password';
  String get or => fa ? 'یا' : 'or';
  String get googleLogin => fa ? 'ورود با گوگل' : 'Continue with Google';
  String get noAccount => fa ? 'حساب نداری؟ ' : "Don't have an account? ";
  String get haveAccount => fa ? 'حساب داری؟ ' : 'Already have an account? ';
  String correctOf(int c, int n) => fa ? '$c از $n درست' : '$c of $n correct';
  String score(int v) => fa ? 'امتیاز: $v' : 'Score: $v';
  String negative(int n) => fa
      ? 'نمره‌ی منفی: $n — $n سؤال رو بی‌جواب رد کردی.'
      : 'Negative marks: $n — you skipped $n question${n == 1 ? '' : 's'} unanswered.';
  String playlistCreated(String title) => fa
      ? 'پلی‌لیست «$title» ساخته شد. از صفحه‌ی پخش مرورش کن.'
      : 'Playlist "$title" created. Review it from the player screen.';
  String get noPlaylistsYet => fa
      ? 'هنوز پلی‌لیستی نداری — + رو بزن و اولیش رو بساز'
      : 'No playlists yet — press + to create your first one';
  String get playlistPrefix => fa ? 'پلی‌لیست: ' : 'Playlist: ';
  String get playlistEmpty =>
      fa ? 'این پلی‌لیست خالیه' : 'This playlist is empty';
  String get playlistEmptyHint => fa
      ? 'برو به عبارات و پلی‌لیستت رو پر کن'
      : 'Go to phrases and fill your playlist';
  String get goToPhrases => fa ? 'برو به عبارات' : 'Go to phrases';
  String get clickToUpload => fa ? 'برای آپلود بزن' : 'Click to upload';
  String get playlistName => fa ? 'نام پلی‌لیست' : 'Playlist name';
  String get couldNotCreatePlaylist =>
      fa ? 'پلی‌لیست ساخته نشد.' : 'Could not create the playlist.';
  String get noCategory => fa ? 'بدون دسته' : 'No Category';
  String get goToPlaylist => fa ? 'برو به پلی‌لیست' : 'Go to playlist';
  // Playlist card (Ali, 28 Dec 2026): the label says the word
  // leaves this playlist only — it is not deleted everywhere.
  String get removeFromPlaylist =>
      fa ? 'حذف از پلی‌لیست' : 'Remove from playlist';
  String get meaningRepeat => fa ? 'تکرار معنی' : 'Meaning repeat';
  String get loopRepeat => fa ? 'تکرار حلقه' : 'Loop repeat';
  // Quiz history chart + perfect-score celebration
  // (Ali, 28 Dec 2026).
  String get quizHistory => fa ? 'روند نمره‌های آزمون' : 'Quiz score history';
  String get quizHistoryEmpty => fa
      ? 'هنوز آزمونی ثبت نشده است. اولین آزمون را انجام دهید تا روند نمره‌ها اینجا نمایش داده شود.'
      : 'No quizzes recorded yet. Take your first quiz and your score trend will appear here.';
  String get latestScore => fa ? 'آخرین نمره' : 'Latest';
  String get bestScore => fa ? 'بهترین' : 'Best';
  String get averageScore => fa ? 'میانگین' : 'Average';
  String get perfectScore =>
      fa ? 'تبریک! نمرهٔ کامل گرفتی 🎉' : 'Congratulations! Perfect score 🎉';
}
