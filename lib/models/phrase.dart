class Phrase {
  final int id;
  final String phrase;
  final String? picture;
  final String? voice;
  final String? voiceSecond;
  final int? categoryId;
  final int? mainCategoryId;
  final int repeat;
  final int firstRepeat;
  final int secondRepeat;
  final int? priority;
  // CEFR learner level: 'none' (unrestricted, default) or A1..C2.
  final String level;
  // Oxford 5000 membership (Ali, 25 Dec 2026): the app shows ONLY
  // is_oxford5000=true phrases; every extra stays in the database
  // untouched but is never loaded or displayed. Defaults false so
  // a pre-Oxford Hive cache (which has no such field) can never
  // leak extras onto the screen before the refresh lands.
  final bool isOxford5000;

  Phrase({
    required this.id,
    required this.phrase,
    this.picture,
    this.voice,
    this.voiceSecond,
    this.categoryId,
    this.mainCategoryId,
    this.repeat = 1,
    this.firstRepeat = 1,
    this.secondRepeat = 1,
    this.priority,
    this.level = 'none',
    this.isOxford5000 = false,
  });

  /// Normalized level: empty/null/whitespace counts as 'none'
  /// (same rule as the web strict level filter).
  String get normalizedLevel {
    final v = level.trim();
    if (v.isEmpty) return 'none';
    return v.toLowerCase() == 'none' ? 'none' : v.toUpperCase();
  }

  factory Phrase.fromJson(Map<String, dynamic> json) {
    return Phrase(
      id: json['id'] is int ? json['id'] : int.parse(json['id'].toString()),
      phrase: json['phrase'] ?? '',
      picture: json['picture'],
      voice: json['voice'],
      voiceSecond: json['voice_second'],
      categoryId: json['category_id'] != null
          ? (json['category_id'] is int
                ? json['category_id']
                : int.parse(json['category_id'].toString()))
          : null,
      mainCategoryId: json['main_category_id'] != null
          ? (json['main_category_id'] is int
                ? json['main_category_id']
                : int.parse(json['main_category_id'].toString()))
          : null,
      repeat: json['repeat'] != null
          ? (json['repeat'] is int
                ? json['repeat']
                : int.parse(json['repeat'].toString()))
          : 1,
      firstRepeat: json['first_repeat'] != null
          ? (json['first_repeat'] is int
                ? json['first_repeat']
                : int.parse(json['first_repeat'].toString()))
          : 1,
      secondRepeat: json['second_repeat'] != null
          ? (json['second_repeat'] is int
                ? json['second_repeat']
                : int.parse(json['second_repeat'].toString()))
          : 1,
      level: (json['level'] as String?)?.trim().isNotEmpty == true
          ? json['level'] as String
          : 'none',
      isOxford5000:
          json['is_oxford5000'] == true || json['is_oxford5000'] == 'true',
      priority: json['priority'] != null
          ? (json['priority'] is int
                ? json['priority']
                : int.parse(json['priority'].toString()))
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'phrase': phrase,
      'picture': picture,
      'voice': voice,
      'voice_second': voiceSecond,
      'category_id': categoryId,
      'main_category_id': mainCategoryId,
      'repeat': repeat,
      'first_repeat': firstRepeat,
      'second_repeat': secondRepeat,
      'priority': priority,
      'level': level,
      'is_oxford5000': isOxford5000,
    };
  }

  Phrase copyWith({
    int? id,
    String? phrase,
    String? picture,
    String? voice,
    String? voiceSecond,
    int? categoryId,
    int? mainCategoryId,
    int? repeat,
    int? firstRepeat,
    int? secondRepeat,
    int? priority,
    String? level,
    bool? isOxford5000,
  }) {
    return Phrase(
      id: id ?? this.id,
      phrase: phrase ?? this.phrase,
      picture: picture ?? this.picture,
      voice: voice ?? this.voice,
      voiceSecond: voiceSecond ?? this.voiceSecond,
      categoryId: categoryId ?? this.categoryId,
      mainCategoryId: mainCategoryId ?? this.mainCategoryId,
      repeat: repeat ?? this.repeat,
      firstRepeat: firstRepeat ?? this.firstRepeat,
      secondRepeat: secondRepeat ?? this.secondRepeat,
      priority: priority ?? this.priority,
      level: level ?? this.level,
      isOxford5000: isOxford5000 ?? this.isOxford5000,
    );
  }
}
