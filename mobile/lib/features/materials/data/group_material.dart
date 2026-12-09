/// A file shared with the group (`course_materials` on the server). Its file
/// fields always describe the current (latest) version.
class GroupMaterial {
  /// Sent as the subject when the uploader picked none; the server would
  /// otherwise substitute its own default subject.
  static const noSubjectCode = 'none';

  final String id;
  final String title;
  final String? subjectTitle;

  /// Creator of the material: the only one who may delete it.
  final String uploaderId;
  final String uploaderName;
  final String fileName;

  /// Stored file name, downloadable at `/files/<filePath>`.
  final String filePath;
  final int fileSize;
  final int createdAt;

  /// Time of the last version upload (equals [createdAt] for one version).
  final int updatedAt;

  /// Number of versions (1 for servers without version history).
  final int versionCount;

  /// Text extraction state of the current version: `pending`, `ready`,
  /// `failed`, `unsupported`; null when the server does not report it.
  final String? textStatus;

  const GroupMaterial({
    required this.id,
    required this.title,
    required this.subjectTitle,
    required this.uploaderId,
    required this.uploaderName,
    required this.fileName,
    required this.filePath,
    required this.fileSize,
    required this.createdAt,
    int? updatedAt,
    this.versionCount = 1,
    this.textStatus,
  }) : updatedAt = updatedAt ?? createdAt;

  /// Content search cannot use this file (scan, archive, broken file).
  bool get textUnavailable =>
      textStatus == 'unsupported' || textStatus == 'failed';

  factory GroupMaterial.fromJson(Map<String, dynamic> json) {
    final code = json['subject_code']?.toString();
    final subject = (json['subject_title'] as String?)?.trim();
    final createdAt = (json['created_at'] as num?)?.toInt() ?? 0;
    final versions = (json['version_count'] as num?)?.toInt() ?? 1;
    return GroupMaterial(
      id: json['id']?.toString() ?? '',
      title: (json['title'] as String?)?.trim() ?? '',
      subjectTitle: code == noSubjectCode || subject == null || subject.isEmpty
          ? null
          : subject,
      uploaderId: json['uploader_id']?.toString() ?? '',
      uploaderName: (json['uploader_name'] as String?)?.trim() ?? '',
      fileName: json['file_name']?.toString() ?? '',
      filePath: json['file_path']?.toString() ?? '',
      fileSize: (json['file_size'] as num?)?.toInt() ?? 0,
      createdAt: createdAt,
      updatedAt: (json['updated_at'] as num?)?.toInt() ?? createdAt,
      versionCount: versions < 1 ? 1 : versions,
      textStatus: json['text_status'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subject_code': subjectTitle ?? noSubjectCode,
    'subject_title': subjectTitle ?? '',
    'uploader_id': uploaderId,
    'uploader_name': uploaderName,
    'file_name': fileName,
    'file_path': filePath,
    'file_size': fileSize,
    'created_at': createdAt,
    'updated_at': updatedAt,
    'version_count': versionCount,
    'text_status': textStatus,
  };
}

/// One uploaded file of a material (`GET /materials/:id/versions`).
class MaterialVersion {
  final String id;
  final int versionNo;
  final String fileName;
  final String filePath;
  final int fileSize;
  final String uploaderId;
  final String uploaderName;
  final String? comment;
  final int createdAt;
  final bool isCurrent;

  const MaterialVersion({
    required this.id,
    required this.versionNo,
    required this.fileName,
    required this.filePath,
    required this.fileSize,
    required this.uploaderId,
    required this.uploaderName,
    required this.comment,
    required this.createdAt,
    required this.isCurrent,
  });

  factory MaterialVersion.fromJson(Map<String, dynamic> json) {
    final comment = (json['comment'] as String?)?.trim();
    return MaterialVersion(
      id: json['id']?.toString() ?? '',
      versionNo: (json['version_no'] as num?)?.toInt() ?? 1,
      fileName: json['file_name']?.toString() ?? '',
      filePath: json['file_path']?.toString() ?? '',
      fileSize: (json['file_size'] as num?)?.toInt() ?? 0,
      uploaderId: json['uploader_id']?.toString() ?? '',
      uploaderName: (json['uploader_name'] as String?)?.trim() ?? '',
      comment: comment == null || comment.isEmpty ? null : comment,
      createdAt: (json['created_at'] as num?)?.toInt() ?? 0,
      isCurrent: json['is_current'] == true,
    );
  }
}

/// A content search result (`GET /materials/search`).
class MaterialSearchHit {
  final GroupMaterial material;

  /// Text around the first match, from the file or the description.
  final String? snippet;

  /// `page`, `slide` or null (DOCX / TXT have no pages).
  final String? locationKind;
  final int? location;

  /// `title` (metadata) or `content` (text inside the file).
  final String matchedIn;

  const MaterialSearchHit({
    required this.material,
    this.snippet,
    this.locationKind,
    this.location,
    this.matchedIn = 'title',
  });

  factory MaterialSearchHit.fromJson(Map<String, dynamic> json) {
    final snippet = (json['snippet'] as String?)?.trim();
    return MaterialSearchHit(
      material: GroupMaterial.fromJson(
        (json['material'] as Map?)?.cast<String, dynamic>() ?? const {},
      ),
      snippet: snippet == null || snippet.isEmpty ? null : snippet,
      locationKind: json['location_kind'] as String?,
      location: (json['location'] as num?)?.toInt(),
      matchedIn: json['matched_in']?.toString() ?? 'title',
    );
  }
}
