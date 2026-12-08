import 'package:equatable/equatable.dart';

class AttachmentModel extends Equatable {
  final String id;
  final String? deadlineId;
  final String? lessonId;
  final String fileName;
  final String relativePath;
  final String fileType; // 'pdf' | 'image' | 'doc' | 'link' | 'other'
  final DateTime createdAt;

  const AttachmentModel({
    required this.id,
    this.deadlineId,
    this.lessonId,
    required this.fileName,
    required this.relativePath,
    this.fileType = 'other',
    required this.createdAt,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'deadline_id': deadlineId,
      'lesson_id': lessonId,
      'file_name': fileName,
      'relative_path': relativePath,
      'file_type': fileType,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory AttachmentModel.fromMap(Map<String, dynamic> map) {
    return AttachmentModel(
      id: map['id'] as String,
      deadlineId: map['deadline_id'] as String?,
      lessonId: map['lesson_id'] as String?,
      fileName: map['file_name'] as String,
      relativePath: map['relative_path'] as String,
      fileType: (map['file_type'] as String?) ?? 'other',
      createdAt: DateTime.parse(map['created_at'] as String),
    );
  }

  @override
  List<Object?> get props => [id, deadlineId, lessonId, fileName, relativePath, fileType, createdAt];
}
