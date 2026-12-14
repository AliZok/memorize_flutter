import 'package:flutter/material.dart';

// Category icons, mirroring the web PlayView CATEGORY_ICONS map
// (MDI names there, closest Material icons here), keyed by category
// id. Unknown/future categories fall back to a folder, like the web.
const Map<int, IconData> categoryIcons = {
  1: Icons.apple, // Fruits (mdi-food-apple)
  2: Icons.accessibility_new, // Body (mdi-human)
  3: Icons.lightbulb_outline, // Consepts
  4: Icons.folder_outlined, // No Category
  5: Icons.mood, // Emotions (mdi-emoticon-outline)
  6: Icons.shower, // Hygiene (mdi-shower-head)
  7: Icons.waving_hand, // Greetings & Introductions (mdi-hand-wave)
  8: Icons.family_restroom, // Family & Friends (mdi-home-heart)
  9: Icons.schedule, // Numbers, Time & Dates (mdi-calendar-clock)
  10: Icons.palette, // Colors & Descriptions
  11: Icons.restaurant, // Food & Drink (mdi-silverware-fork-knife)
  12: Icons.weekend, // Home & Furniture (mdi-sofa)
  13: Icons.wb_sunny, // Daily Routine (mdi-white-balance-sunny)
  14: Icons.checkroom, // Clothes (mdi-tshirt-crew)
  15: Icons.pets, // Animals (mdi-paw)
  16: Icons.public, // Countries & Nationalities (mdi-earth)
  17: Icons.wb_cloudy, // Weather (mdi-weather-partly-cloudy)
  18: Icons.shopping_cart, // Shopping & Money (mdi-cart)
  19: Icons.flight, // Travel & Transport (mdi-airplane)
  20: Icons.place, // Places in Town & Directions (mdi-map-marker)
  21: Icons.monitor_heart, // Health & Body (mdi-heart-pulse)
  22: Icons.work, // Work & Jobs (mdi-briefcase)
  23: Icons.school, // School & Education
  24: Icons.sports_soccer, // Hobbies & Sports (mdi-soccer)
  25: Icons.park, // Nature (mdi-tree)
  26: Icons.sentiment_very_satisfied, // Feelings & Personality
  27: Icons.laptop, // Technology & Internet
  28: Icons.favorite, // Relationships (mdi-heart-multiple)
  29: Icons.recycling, // Environment (mdi-recycle)
  30: Icons.newspaper, // News & Media
  31: Icons.account_balance, // Money & Banking (mdi-bank)
  32: Icons.business_center, // Work & Career
  33: Icons.menu_book, // Education & Learning
  34: Icons.self_improvement, // Health & Lifestyle
  35: Icons.travel_explore, // Travel & Culture
  36: Icons.location_city, // Society & Environment
  37: Icons.smartphone, // Technology & Media
  38: Icons.payments, // Money & Business
  39: Icons.volunteer_activism, // Feelings & Relationships
  40: Icons.history_edu, // Academic & Research
  41: Icons.trending_up, // Business & Finance
  42: Icons.gavel, // Law & Politics
  43: Icons.science, // Science & Technology
  44: Icons.auto_stories, // Arts & Literature
  45: Icons.psychology, // Health & Psychology
  46: Icons.language, // Global Issues
  47: Icons.forum, // Communication & Media
  48: Icons.balance, // Philosophy & Ethics
  49: Icons.library_books, // Literature & Rhetoric
  50: Icons.query_stats, // Advanced Business & Economics
  51: Icons.rocket_launch, // Science & Innovation
  52: Icons.handshake, // Politics & Diplomacy
  53: Icons.psychology_alt, // Psychology & Human Nature
  54: Icons.eco, // Environment & Future
  55: Icons.translate, // Language & Expression
  56: Icons.luggage, // Travel & Tourism (mdi-bag-suitcase)
  57: Icons.corporate_fare, // Work & Business (mdi-office-building)
  58: Icons.fitness_center, // Health & Lifestyle (mdi-dumbbell)
  59: Icons.edit_note, // Study & Skills (mdi-notebook-edit-outline)
  60: Icons.groups, // Daily Life & Society (mdi-account-group)
  61: Icons.local_movies, // Entertainment & Movies (mdi-popcorn)
  62: Icons.local_police, // Law & Crime (mdi-gavel)
  63: Icons.flag, // Politics & Government (mdi-flag)
  64: Icons.biotech, // Science & Nature (mdi-microscope)
  65: Icons.theater_comedy, // Arts & Entertainment (mdi-theater)
  66: Icons.home_outlined, // Home & Daily Life (mdi-home-outline)
  67: Icons.chat_bubble_outline, // Communication & Language (mdi-message-text-outline)
  68: Icons.emoji_events, // Sport & Leisure (mdi-trophy-outline)
  69: Icons.soup_kitchen, // Food & Cooking (mdi-chef-hat)
  70: Icons.bubble_chart_outlined, // Abstract Concepts & Thinking (mdi-thought-bubble-outline)
  71: Icons.badge_outlined, // Character & Behaviour (mdi-account-star-outline)
  72: Icons.favorite_border, // Emotions & Relationships (mdi-heart-flash)
  73: Icons.supervisor_account_outlined, // Work, Career & Leadership (mdi-briefcase-variant-outline)
  74: Icons.school_outlined, // Education & Knowledge (mdi-school-outline)
  75: Icons.castle, // History, Culture & Heritage (mdi-castle)
  76: Icons.shield_outlined, // Politics, Power & Conflict (mdi-sword-cross)
  77: Icons.factory_outlined, // Economy, Trade & Industry (mdi-factory)
  78: Icons.solar_power, // Environment, Climate & Energy (mdi-solar-power)
  79: Icons.satellite_alt, // Science, Space & Nature (mdi-telescope)
  80: Icons.smart_toy_outlined, // Technology, AI & Digital Life (mdi-robot-outline)
  81: Icons.movie_outlined, // Arts, Film & Storytelling (mdi-movie-open-outline)
  82: Icons.museum_outlined, // History & Civilisation (mdi-pillar)
  83: Icons.policy_outlined, // Law, Justice & Society (mdi-scale-unbalanced)
  84: Icons.library_music_outlined, // Arts, Music & Aesthetics (mdi-music-clef-treble)
  85: Icons.movie_filter_outlined, // Film, Theatre & Storytelling (mdi-filmstrip)
  86: Icons.diversity_1_outlined, // Emotions, Character & Relationships (mdi-heart-multiple-outline)
  87: Icons.manage_accounts_outlined, // Work, Leadership & Organisations (mdi-account-tie-outline)
  88: Icons.import_contacts_outlined, // Education, Academia & Research (mdi-book-search-outline)
  89: Icons.developer_board_outlined, // Technology, AI & Digital Culture (mdi-chip)
  90: Icons.medical_services_outlined, // Health, Medicine & the Body (mdi-stethoscope)
  91: Icons.forest_outlined, // Nature, Animals & the Physical World (mdi-forest-outline)
  92: Icons.dinner_dining_outlined, // Food, Home & Everyday Nuance (mdi-pot-steam-outline)
  93: Icons.explore_outlined, // Travel, Places & Cultures (mdi-compass-outline)
  94: Icons.military_tech_outlined, // Sport, Leisure & Competition (mdi-medal-outline)
  95: Icons.currency_exchange_outlined, // Money, Trade & Global Economy (mdi-hand-coin-outline)
  96: Icons.campaign_outlined, // Media, Communication & Public Discourse (mdi-bullhorn-outline)
  97: Icons.format_quote_outlined, // Idioms, Proverbs & Figurative Language (mdi-format-quote-close-outline)
};

IconData categoryIcon(int? categoryId) =>
    categoryIcons[categoryId] ?? Icons.folder_outlined;
