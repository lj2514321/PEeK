import 'package:embyplayer/src/core/domain/media_item.dart';

/// Data model representing a favorited/bookmarked actor backed by [MediaPerson].
class ActorFavorite {
  ActorFavorite({
    required String id,
    required String name,
    String? role,
    Uri? imageUri,
    Map<String, String> imageHeaders = const {},
    required this.savedAt,
  }) : person = MediaPerson(
         id: id,
         name: name,
         type: 'Actor',
         role: role,
         imageUri: imageUri,
         imageHeaders: imageHeaders,
       );

  const ActorFavorite.fromPerson({required this.person, required this.savedAt});

  final MediaPerson person;
  final DateTime savedAt;

  String get id => person.id;
  String get name => person.name;
  String? get role => person.role;
  Uri? get imageUri => person.imageUri;
  Map<String, String> get imageHeaders => person.imageHeaders;

  factory ActorFavorite.fromMediaPerson(MediaPerson person) {
    return ActorFavorite.fromPerson(person: person, savedAt: DateTime.now());
  }

  factory ActorFavorite.fromJson(Map<String, dynamic> json) {
    final parsed = MediaPerson.fromJson({
      ...json,
      'name': (json['name'] as String?)?.isNotEmpty == true
          ? json['name']
          : '未知演员',
      'type': (json['type'] as String?)?.isNotEmpty == true
          ? json['type']
          : 'Actor',
    });
    return ActorFavorite.fromPerson(
      person: parsed,
      savedAt: json['savedAt'] != null
          ? DateTime.tryParse(json['savedAt'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {...person.toJson(), 'savedAt': savedAt.toIso8601String()};
  }

  MediaPerson toMediaPerson() => person;

  MediaItem toMediaItem() {
    return MediaItem(
      id: id,
      name: name,
      kind: MediaItemKind.person,
      imageUri: imageUri,
      imageHeaders: imageHeaders,
    );
  }
}
