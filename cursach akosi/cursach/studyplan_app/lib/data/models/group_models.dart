import 'package:equatable/equatable.dart';

/// Модели группы: участники, общие ДЗ, сообщения чата и материалы.
/// В группе все участники равны (ролей нет).

DateTime _date(dynamic v) => DateTime.tryParse(v?.toString() ?? '') ?? DateTime.now();

class GroupMember extends Equatable {
  final String id;
  final String fullName;
  final bool isMe;

  const GroupMember({required this.id, required this.fullName, this.isMe = false});

  factory GroupMember.fromJson(Map<String, dynamic> j) => GroupMember(
        id: j['id'] as String,
        fullName: (j['full_name'] ?? 'Участник').toString(),
        isMe: j['is_me'] == true,
      );

  Map<String, dynamic> toJson() => {'id': id, 'full_name': fullName, 'is_me': isMe};

  @override
  List<Object?> get props => [id, fullName, isMe];
}

class GroupHomework extends Equatable {
  final String id;
  final String? authorId;
  final String authorName;
  final String? subjectTitle;
  final String title;
  final String? description;
  final DateTime dueDate;
  final bool isMine;
  final bool isDeleted;
  final DateTime createdAt;

  const GroupHomework({
    required this.id,
    this.authorId,
    required this.authorName,
    this.subjectTitle,
    required this.title,
    this.description,
    required this.dueDate,
    this.isMine = false,
    this.isDeleted = false,
    required this.createdAt,
  });

  factory GroupHomework.fromJson(Map<String, dynamic> j) => GroupHomework(
        id: j['id'] as String,
        authorId: j['author_id'] as String?,
        authorName: (j['author_name'] ?? 'Участник').toString(),
        subjectTitle: j['subject_title'] as String?,
        title: (j['title'] ?? '').toString(),
        description: j['description'] as String?,
        dueDate: _date(j['due_date']),
        isMine: j['is_mine'] == true,
        isDeleted: j['is_deleted'] == true,
        createdAt: _date(j['created_at']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'author_id': authorId,
        'author_name': authorName,
        'subject_title': subjectTitle,
        'title': title,
        'description': description,
        'due_date': dueDate.toUtc().toIso8601String(),
        'is_mine': isMine,
        'is_deleted': isDeleted,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  @override
  List<Object?> get props => [id, title, subjectTitle, description, dueDate, isMine, isDeleted];
}

class GroupMessage extends Equatable {
  final int id;
  final String kind; // text | homework | material | system
  final String body;
  final String? authorId;
  final String authorName;
  final bool isMine;
  final DateTime createdAt;
  final GroupHomework? homework;

  const GroupMessage({
    required this.id,
    required this.kind,
    required this.body,
    this.authorId,
    required this.authorName,
    this.isMine = false,
    required this.createdAt,
    this.homework,
  });

  bool get isHomework => kind == 'homework' && homework != null;

  factory GroupMessage.fromJson(Map<String, dynamic> j) {
    final hw = j['homework'] as Map<String, dynamic>?;
    return GroupMessage(
      id: (j['id'] as num).toInt(),
      kind: (j['kind'] ?? 'text').toString(),
      body: (j['body'] ?? '').toString(),
      authorId: j['author_id'] as String?,
      authorName: (j['author_name'] ?? 'Участник').toString(),
      isMine: j['is_mine'] == true,
      createdAt: _date(j['created_at']),
      homework: hw == null
          ? null
          : GroupHomework.fromJson({
              ...hw,
              'author_name': j['author_name'],
              'author_id': j['author_id'],
              'is_mine': j['is_mine'],
              'created_at': j['created_at'],
            }),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'body': body,
        'author_id': authorId,
        'author_name': authorName,
        'is_mine': isMine,
        'created_at': createdAt.toUtc().toIso8601String(),
        'homework': homework?.toJson(),
      };

  @override
  List<Object?> get props => [id, kind, body, homework];
}

class GroupMaterial extends Equatable {
  final String id;
  final String fileName;
  final String? mime;
  final int size;
  final String authorName;
  final bool isMine;
  final DateTime createdAt;

  const GroupMaterial({
    required this.id,
    required this.fileName,
    this.mime,
    required this.size,
    required this.authorName,
    this.isMine = false,
    required this.createdAt,
  });

  factory GroupMaterial.fromJson(Map<String, dynamic> j) => GroupMaterial(
        id: j['id'] as String,
        fileName: (j['file_name'] ?? '').toString(),
        mime: j['mime'] as String?,
        size: (j['size'] as num?)?.toInt() ?? 0,
        authorName: (j['author_name'] ?? 'Участник').toString(),
        isMine: j['is_mine'] == true,
        createdAt: _date(j['created_at']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'file_name': fileName,
        'mime': mime,
        'size': size,
        'author_name': authorName,
        'is_mine': isMine,
        'created_at': createdAt.toUtc().toIso8601String(),
      };

  /// «4,2 МБ», «850 КБ»
  String get sizeLabel {
    if (size >= 1024 * 1024) return '${(size / 1024 / 1024).toStringAsFixed(1).replaceAll('.', ',')} МБ';
    if (size >= 1024) return '${(size / 1024).round()} КБ';
    return '$size Б';
  }

  @override
  List<Object?> get props => [id, fileName, size, authorName, isMine];
}
