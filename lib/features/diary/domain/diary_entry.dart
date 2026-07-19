/// 日记重写风格。
enum DiaryWritingStyle { concise, delicate, personal }

/// 日记条目模型：同时保留原始素材、润色内容和情绪信息。
class DiaryEntry {
  const DiaryEntry({
    required this.id,
    required this.date,
    required this.rawContent,
    required this.polishedContent,
    required this.moodTag,
    required this.moodScore,
  });

  final String id;
  final DateTime date;
  final String rawContent;
  final String polishedContent;
  final String moodTag;
  final int moodScore;

  bool get hasGenerated => polishedContent.trim().isNotEmpty;
  List<String> get rawSegments {
    return rawContent
        .split(RegExp(r'[;\n]'))
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .toList();
  }

  DiaryEntry copyWith({
    String? id,
    DateTime? date,
    String? rawContent,
    String? polishedContent,
    String? moodTag,
    int? moodScore,
  }) {
    return DiaryEntry(
      id: id ?? this.id,
      date: date ?? this.date,
      rawContent: rawContent ?? this.rawContent,
      polishedContent: polishedContent ?? this.polishedContent,
      moodTag: moodTag ?? this.moodTag,
      moodScore: moodScore ?? this.moodScore,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'date': date.toIso8601String(),
      'rawContent': rawContent,
      'polishedContent': polishedContent,
      'moodTag': moodTag,
      'moodScore': moodScore,
    };
  }

  factory DiaryEntry.fromJson(Map<String, dynamic> json) {
    return DiaryEntry(
      id: json['id'] as String,
      date: DateTime.parse(json['date'] as String),
      rawContent: json['rawContent'] as String,
      polishedContent: json['polishedContent'] as String,
      moodTag: json['moodTag'] as String,
      moodScore: json['moodScore'] as int,
    );
  }
}
