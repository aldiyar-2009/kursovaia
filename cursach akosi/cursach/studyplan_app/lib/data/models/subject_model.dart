import 'package:equatable/equatable.dart';

class SubjectModel extends Equatable {
  final String id;
  final String userId;
  final String title;
  final String? teacherName;
  final String colorHex;
  final String syncStatus; // 'synced' | 'pending_create' | 'pending_update' | 'pending_delete'
  final bool isDeleted;
  final DateTime updatedAt;

  const SubjectModel({
    required this.id,
    required this.userId,
    required this.title,
    this.teacherName,
    this.colorHex = '#0F766E',
    this.syncStatus = 'pending_create',
    this.isDeleted = false,
    required this.updatedAt,
  });

  SubjectModel copyWith({
    String? id,
    String? userId,
    String? title,
    String? teacherName,
    String? colorHex,
    String? syncStatus,
    bool? isDeleted,
    DateTime? updatedAt,
  }) {
    return SubjectModel(
      id: id ?? this.id,
      userId: userId ?? this.userId,
      title: title ?? this.title,
      teacherName: teacherName ?? this.teacherName,
      colorHex: colorHex ?? this.colorHex,
      syncStatus: syncStatus ?? this.syncStatus,
      isDeleted: isDeleted ?? this.isDeleted,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'user_id': userId,
      'title': title,
      'teacher_name': teacherName,
      'color_hex': colorHex,
      'sync_status': syncStatus,
      'is_deleted': isDeleted ? 1 : 0,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory SubjectModel.fromMap(Map<String, dynamic> map) {
    return SubjectModel(
      id: map['id'] as String,
      userId: map['user_id'] as String,
      title: map['title'] as String,
      teacherName: map['teacher_name'] as String?,
      colorHex: (map['color_hex'] as String?) ?? '#0F766E',
      syncStatus: (map['sync_status'] as String?) ?? 'synced',
      isDeleted: (map['is_deleted'] as int?) == 1,
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  Map<String, dynamic> toSyncJson() {
    return {
      'id': id,
      'title': title,
      'teacher_name': teacherName,
      'color_hex': colorHex,
      'is_deleted': isDeleted,
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory SubjectModel.fromSyncJson(Map<String, dynamic> json, {String? defaultUserId}) {
    return SubjectModel(
      id: json['id'] as String,
      userId: (json['user_id'] as String?) ?? defaultUserId ?? '',
      title: json['title'] as String,
      teacherName: json['teacher_name'] as String?,
      colorHex: (json['color_hex'] as String?) ?? '#0F766E',
      syncStatus: 'synced',
      isDeleted: json['is_deleted'] == true || json['is_deleted'] == 1,
      updatedAt: DateTime.parse(json['updated_at'] as String),
    );
  }

  @override
  List<Object?> get props => [id, userId, title, teacherName, colorHex, syncStatus, isDeleted, updatedAt];
}
