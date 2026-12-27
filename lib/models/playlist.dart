class Playlist {
  final int id;
  final String title;
  final String? image;
  final String? createdAt;
  // Owner (Ali, 25 Dec 2026): playlists are per-user.
  final String? userId;
  // Default playlist shown to everyone, guests included
  // (Ali, 27 Dec 2026: greeting-a1). Removing it only hides
  // it from that user's own account.
  final bool isDefault;

  Playlist({
    required this.id,
    required this.title,
    this.image,
    this.createdAt,
    this.userId,
    this.isDefault = false,
  });

  factory Playlist.fromJson(Map<String, dynamic> json) {
    return Playlist(
      id: json['id'] is int ? json['id'] : int.parse(json['id'].toString()),
      title: json['title'] ?? '',
      image: json['image'],
      createdAt: json['created_at'],
      userId: json['user_id'],
      isDefault: json['is_default'] == true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'image': image,
      'created_at': createdAt,
      'user_id': userId,
      'is_default': isDefault,
    };
  }
}
