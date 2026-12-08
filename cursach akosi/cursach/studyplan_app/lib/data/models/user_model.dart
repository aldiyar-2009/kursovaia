import 'package:equatable/equatable.dart';

/// Студент, вошедший через SmartNation. Ролей нет — в группе все участники равны.
class UserModel extends Equatable {
  final String id;
  final String? login; // ИИН / логин SmartNation
  final String? fullName;
  final String? snGroup; // группа колледжа, например «ПО2406»
  final String? groupId;
  final String? token;
  final DateTime createdAt;
  final DateTime updatedAt;

  const UserModel({
    required this.id,
    this.login,
    this.fullName,
    this.snGroup,
    this.groupId,
    this.token,
    required this.createdAt,
    required this.updatedAt,
  });

  UserModel copyWith({
    String? id,
    String? login,
    String? fullName,
    String? snGroup,
    String? groupId,
    bool clearGroup = false,
    String? token,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return UserModel(
      id: id ?? this.id,
      login: login ?? this.login,
      fullName: fullName ?? this.fullName,
      snGroup: snGroup ?? this.snGroup,
      groupId: clearGroup ? null : (groupId ?? this.groupId),
      token: token ?? this.token,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'login': login,
      'full_name': fullName,
      'sn_group': snGroup,
      'group_id': groupId,
      'token': token,
      'is_guest': 0,
      'created_at': createdAt.toUtc().toIso8601String(),
      'updated_at': updatedAt.toUtc().toIso8601String(),
    };
  }

  factory UserModel.fromMap(Map<String, dynamic> map) {
    return UserModel(
      id: map['id'] as String,
      login: map['login'] as String?,
      fullName: map['full_name'] as String?,
      snGroup: map['sn_group'] as String?,
      groupId: map['group_id'] as String?,
      token: map['token'] as String?,
      createdAt: DateTime.parse(map['created_at'] as String),
      updatedAt: DateTime.parse(map['updated_at'] as String),
    );
  }

  factory UserModel.fromJson(Map<String, dynamic> json, {String? token}) {
    return UserModel(
      id: json['id'] as String,
      login: json['login'] as String?,
      fullName: json['full_name'] as String?,
      snGroup: json['sn_group'] as String?,
      groupId: json['group_id'] as String?,
      token: token,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
      updatedAt: json['updated_at'] != null
          ? DateTime.parse(json['updated_at'] as String)
          : DateTime.now(),
    );
  }

  @override
  List<Object?> get props => [id, login, fullName, snGroup, groupId, token];
}
