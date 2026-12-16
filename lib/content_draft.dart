class ContentDraft {
  const ContentDraft({
    required this.id,
    required this.title,
    required this.updatedAt,
    this.text = '',
    this.photos = const [],
    this.results = const {},
  });

  final String id;
  final String title;
  final DateTime updatedAt;
  final String text;
  final List<String> photos;
  final Map<String, String> results;

  bool get locked => results.values.any(
    (value) => value.startsWith('sent:') || value == 'sending',
  );

  ContentDraft copyWith({
    String? title,
    String? text,
    List<String>? photos,
    Map<String, String>? results,
  }) => ContentDraft(
    id: id,
    title: title ?? this.title,
    text: text ?? this.text,
    photos: photos ?? this.photos,
    results: results ?? this.results,
    updatedAt: DateTime.now(),
  );

  factory ContentDraft.fromJson(Map<String, dynamic> json) => ContentDraft(
    id: json['id'] as String,
    title: json['title'] as String,
    text: json['text'] as String? ?? '',
    photos: (json['photos'] as List? ?? const []).whereType<String>().toList(),
    results: Map<String, String>.from(json['results'] as Map? ?? const {}),
    updatedAt:
        DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
        DateTime(2000),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'text': text,
    'photos': photos,
    'results': results,
    'updatedAt': updatedAt.toIso8601String(),
  };
}
