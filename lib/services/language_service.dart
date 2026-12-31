import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'local_storage_service.dart';

/// Language settings (Ali, 26 Dec 2026).
///
/// Two separate settings:
/// 1. UI language — the language of the app's own texts.
///    فارسی / English now, default English on first entry
///    (no saved choice); a saved fa/en choice persists.
///    Layout stays LTR
///    in both (Ali, 26 Dec 2026): only Persian sentences
///    themselves are right-aligned.
/// 2. Native -> learning pair — who the app is for. Only
///    فارسی-انگلیسی (a Persian speaker learning English)
///    exists now; more pairs come later. This is NOT the
///    UI language and does not swap voices yet.
class LanguageService extends ChangeNotifier {
  LanguageService() {
    _uiLanguage =
        LocalStorageService.getSetting('ui_language', defaultValue: 'en')
            as String;
    if (_uiLanguage != 'fa' && _uiLanguage != 'en') _uiLanguage = 'en';
    _pair =
        LocalStorageService.getSetting('language_pair', defaultValue: 'fa-en')
            as String;
    if (_pair != 'fa-en') _pair = 'fa-en';
  }

  String _uiLanguage = 'en';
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
  // Main-menu / play destination (Ali, 30 Dec 2026): the web
  // main menu calls /play «یادگیری» with a play icon.
  String get learning => fa ? 'یادگیری' : 'Learning';
  String get shufflePlay => fa ? 'پخش تصادفی' : 'Shuffle play';
  // Category playlist dropdown, two parts (Ali, 30 Dec 2026),
  // exact web strings.
  String get newPlaylistFromCategory =>
      fa ? 'پلی‌لیست جدید از این دسته' : 'New playlist from this category';
  String get makeCategoryPlaylist =>
      fa ? 'این دسته را پلی‌لیست کن' : 'Turn this category into a playlist';
  String get addToExistingPlaylist =>
      fa ? 'افزودن به پلی‌لیست موجود' : 'Add to existing playlist';
  String addedToPlaylistNotice(String title) =>
      fa ? 'به پلی‌لیست «$title» افزوده شد.' : 'Added to playlist "$title".';
  String categoryPlaylistCreatedNotice(String title, int count) => fa
      ? 'پلی‌لیست «$title» ساخته شد و $count عبارت به آن افزوده شد.'
      : 'Playlist "$title" created with $count phrases.';
  String categoryPlaylistExistsNotice(String title) => fa
      ? 'پلی‌لیست «$title» از پیش وجود داشت و عبارت‌های تازه به آن افزوده شد.'
      : 'Playlist "$title" already existed; new phrases were added.';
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
  // One short quiz-setup line only (Ali, 30 Dec 2026): no
  // step 1/2, no intro or excess explanations.
  String get chooseQuizScope =>
      fa ? 'گستردگی آزمون را انتخاب کن' : 'Choose the quiz scope';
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

  // --- Bilingual audit (Ali, 28 Dec 2026): every UI string
  // exists in both languages and follows the UI setting. ---
  String get noSentencesAtLevel =>
      fa ? 'هنوز جمله‌ای در این سطح نیست' : 'No sentences at this level yet';
  String get noWordsAtLevel =>
      fa ? 'هنوز کلمه‌ای در این سطح نیست' : 'No words at this level yet';
  String searchResultsFor(String n, String q) =>
      fa ? '$n نتیجه برای "$q"' : '$n results for "$q"';
  String get showingFirst200 =>
      fa ? '۲۰۰ تای اول نمایش داده شد' : 'Showing the first 200';
  String get nothingFound => fa ? 'چیزی پیدا نشد' : 'Nothing found';
  String get levelWord => fa ? 'سطح' : 'Level';
  // 'none' level = آزاد (Ali: never رایگان).
  String get noneLevel => fa ? 'آزاد' : 'None';
  String get changeLanguage => fa ? 'تغییر زبان' : 'Change language';
  String get googleLoginFailed =>
      fa ? 'ورود با گوگل انجام نشد.' : 'Google sign-in did not go through.';
  String get fillEmailPassword => fa
      ? 'لطفاً ایمیل و رمز عبور را وارد کنید.'
      : 'Please fill in email and password.';
  String get wrongEmailPassword =>
      fa ? 'ایمیل یا رمز عبور اشتباه است.' : 'Wrong email or password.';
  String get confirmEmailFirst => fa
      ? 'لطفاً اول ایمیلت را تأیید کن، بعد وارد شو.'
      : 'Please confirm your email first, then log in.';
  String get loginFailed => fa
      ? 'ورود انجام نشد. اتصال را بررسی کن و دوباره تلاش کن.'
      : 'Failed to log in. Check your connection and try again.';
  String get fillAllFields =>
      fa ? 'لطفاً همهٔ فیلدها را پر کنید.' : 'Please fill in all fields.';
  String get passwordsDoNotMatch =>
      fa ? 'رمزهای عبور یکسان نیستند.' : 'Passwords do not match.';
  String get passwordTooShort => fa
      ? 'رمز عبور باید حداقل ۶ کاراکتر باشد.'
      : 'Password must be at least 6 characters.';
  String get accountCreatedConfirm => fa
      ? 'حساب ساخته شد! ایمیلت را برای تأیید بررسی کن، بعد وارد شو.'
      : 'Account created! Check your email to confirm, then log in.';
  String get emailAlreadyRegistered => fa
      ? 'این ایمیل قبلاً ثبت شده است. وارد شو.'
      : 'This email is already registered. Try logging in.';
  String get registerFailed => fa
      ? 'ثبت‌نام انجام نشد. اتصال را بررسی کن و دوباره تلاش کن.'
      : 'Failed to register. Check your connection and try again.';
  String playlistIsEmpty(String title) =>
      fa ? '«$title» خالی است' : '"$title" is empty';
  String get noPlaylistSelected =>
      fa ? 'پلی‌لیستی انتخاب نشده' : 'No playlist selected';
  String get addPhrasesFromPanel => fa
      ? 'از پنل پلی‌لیست به آن عبارت اضافه کن'
      : 'Add phrases to it from the playlist panel';
  String get removeFromAccountTitle =>
      fa ? 'از حساب تو برداشته شود؟' : 'Remove from your account?';
  String get deletePlaylistTitle => fa ? 'حذف پلی‌لیست؟' : 'Delete playlist?';
  String removeFromAccountMessage(String title) => fa
      ? 'پلی‌لیست «$title» فقط از حساب تو برداشته می‌شود و برای بقیه سر جایش می‌ماند. مطمئنی؟'
      : '"$title" will only be removed from your account; it stays for everyone else. Sure?';
  String deleteEmptyPlaylistMessage(String title) => fa
      ? 'پلی‌لیست «$title» خالی است و حذف می‌شود. مطمئنی؟'
      : 'Playlist "$title" is empty and will be deleted. Sure?';
  String deletePlaylistMessage(String title, int n) => fa
      ? 'پلی‌لیست «$title» شامل $n کلمه است. با حذف آن، هر $n کلمه از این پلی‌لیست جدا می‌شوند. مطمئنی؟'
      : 'Playlist "$title" has $n words. Deleting it removes all $n words from this playlist. Sure?';
  String get remove => fa ? 'بردار' : 'Remove';
  String get delete => fa ? 'حذف کن' : 'Delete';
  String get cancel => fa ? 'انصراف' : 'Cancel';
  String get confirm => fa ? 'تأیید' : 'Confirm';
  String get deleting => fa ? 'در حال حذف…' : 'Deleting…';
  String get working => fa ? 'در حال انجام…' : 'Working…';
  String get meaningNotRegistered =>
      fa ? 'معنی فارسی هنوز ثبت نشده' : 'Persian meaning not added yet';
  String get loadingMeaning =>
      fa ? 'در حال بارگذاری معنی…' : 'Loading meaning…';
  String repeatSummary(int main, int loop) => fa
      ? 'تکرار اول: $main • حلقه: $loop'
      : 'First repeat: $main • Loop: $loop';
  String get playlistOverview => fa ? 'نمای کلی پلی‌لیست' : 'Playlist overview';
  String get repeatNotSaved => fa
      ? 'تکرار ذخیره نشد — اتصال را بررسی کن'
      : 'Repeat not saved — check your connection';
  String activePlaylistNotice(String title) =>
      fa ? 'پلی‌لیست فعال: «$title»' : 'Active playlist: "$title"';
  String playlistCreatedNotice(String title) =>
      fa ? 'پلی‌لیست ساخته شد: «$title»' : 'Playlist created: "$title"';
  String playlistOff(String title, String level) => fa
      ? 'پلی‌لیست «$title · $level» خاموش شد'
      : 'Playlist "$title · $level" off';
  String playlistOn(String title, String level, int n) => fa
      ? 'پلی‌لیست «$title · $level» روشن شد — $n عبارت'
      : 'Playlist "$title · $level" on — $n phrases';
  String couldNotSwitchPlaylist(String title) =>
      fa ? 'تعویض پلی‌لیست «$title» نشد' : 'Could not switch playlist "$title"';
  String get removedFromAccount =>
      fa ? 'از حساب تو برداشته شد' : 'Removed from your account';
  String get playlistDeleted =>
      fa ? 'پلی‌لیست تو حذف شد' : 'Your playlist deleted';
  String removedFromPlaylist(String title) =>
      fa ? 'از «$title» حذف شد' : 'Removed from "$title"';
  String couldNotRemoveFromPlaylist(String title) =>
      fa ? 'حذف از «$title» نشد' : 'Could not remove from "$title"';
  String addedToPlaylist(String title) =>
      fa ? 'به «$title» اضافه شد' : 'Added to "$title"';
  String couldNotUpdatePlaylist(String title) =>
      fa ? 'به‌روزرسانی «$title» نشد' : 'Could not update "$title"';
  String get selectPlaylistFirst =>
      fa ? 'اول یک پلی‌لیست انتخاب کن' : 'Select a playlist first';
  String get defaultPlaylistUnchangeable => fa
      ? 'این پلی‌لیست پیش‌فرضه و قابل تغییر نیست'
      : 'This is the default playlist and cannot be changed';
  String get randomOn => fa ? 'تصادفی: روشن' : 'Random: on';
  String get randomOff => fa ? 'تصادفی: خاموش' : 'Random: off';
  String get listEmptyAddPhrases => fa
      ? 'عبارت اضافه کن\nلیست تو خالی است'
      : 'Add your phrases\nYour list is empty';
  String get noVoiceAvailable =>
      fa ? 'صدایی در دسترس نیست' : 'No voice available';
  String get needFourShort => fa
      ? 'حداقل ۴ عبارت عکس‌دار لازم است.'
      : 'At least 4 phrases with pictures are needed.';
  String quizMistakesTitle(String date) =>
      fa ? 'اشتباه‌های آزمون — $date' : 'Quiz mistakes — $date';
  String get couldNotCreatePlaylistRetry => fa
      ? 'پلی‌لیست ساخته نشد. دوباره تلاش کن.'
      : 'Could not create the playlist. Try again.';
  String motivational(int decile) => fa
      ? const [
          'اشکالی نداره — همین شروع کردن خودش یک برد است. دوباره تلاش کن.',
          'شروع خوبی بود. چند تا از این کلمه‌ها را دوباره مرور کن.',
          'داری می‌رسی. اشتباه‌ها را پلی‌لیست کن و برگرد.',
          'خوب پیش می‌روی! هنوز چند قدم تا تسلط مانده.',
          'نصفشان را درست زدی. ادامه بده.',
          'خیلی خوب! بیشتر از نصف درست بود.',
          'آفرین! داری به تسلط نزدیک می‌شوی.',
          'عالی! فقط چند کلمه تا تسلط مانده.',
          'فوق‌العاده! تقریباً همه را بلدی.',
          'بی‌نقص! همه را درست زدی. واقعاً یادشان گرفتی.',
        ][decile.clamp(0, 9)]
      : const [
          "It's okay — just starting is a win by itself. Try again.",
          'A good start. Review a few of these words again.',
          "You're getting there. Turn the mistakes into a playlist and come back.",
          'Going well! Still a few steps away from mastery.',
          'You got half of them right. Keep going.',
          'Very good! More than half correct.',
          'Well done! You are getting close to mastery.',
          'Excellent! Only a few words left to master.',
          'Amazing! You know almost all of them.',
          'Flawless! You got them all. You really learned them.',
        ][decile.clamp(0, 9)];

  // App update alert (Ali, 30 Dec 2026).
  String get updateTitle => fa ? 'نسخهٔ جدید آماده‌ست' : 'A new version is ready';
  String updateBody(String version) => fa
      ? 'نسخهٔ $version منتشر شده است. برای دریافت آن، دکمهٔ دانلود را بزنید.'
      : 'Version $version is available. Tap Download to get it.';
  String updateRequiredBody(String version) => fa
      ? 'برای ادامهٔ استفاده از برنامه، لطفاً نسخهٔ $version را دانلود و نصب کنید.'
      : 'To keep using the app, please download and install version $version.';
  String get updateDownload => fa ? 'دانلود' : 'Download';
  String get updateLater => fa ? 'بعداً' : 'Later';
}
