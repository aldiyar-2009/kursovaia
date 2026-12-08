import 'dart:typed_data';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/network/api_client.dart';
import '../../data/models/group_models.dart';
import '../../data/repositories/group_repository.dart';

// ---------------------------------------------------------------- События

abstract class GroupEvent extends Equatable {
  const GroupEvent();
  @override
  List<Object?> get props => [];
}

/// Участники, ДЗ и материалы группы.
class LoadGroupDataEvent extends GroupEvent {
  const LoadGroupDataEvent();
}

class CreateGroupHomeworkEvent extends GroupEvent {
  final String title;
  final String? subjectTitle;
  final String? description;
  final DateTime dueDate;

  const CreateGroupHomeworkEvent({
    required this.title,
    this.subjectTitle,
    this.description,
    required this.dueDate,
  });

  @override
  List<Object?> get props => [title, subjectTitle, description, dueDate];
}

class DeleteGroupHomeworkEvent extends GroupEvent {
  final String id;
  const DeleteGroupHomeworkEvent(this.id);
  @override
  List<Object?> get props => [id];
}

class UploadMaterialEvent extends GroupEvent {
  final Uint8List bytes;
  final String fileName;
  const UploadMaterialEvent({required this.bytes, required this.fileName});
  @override
  List<Object?> get props => [fileName, bytes.length];
}

class DeleteMaterialEvent extends GroupEvent {
  final String id;
  const DeleteMaterialEvent(this.id);
  @override
  List<Object?> get props => [id];
}

class ClearGroupDataEvent extends GroupEvent {
  const ClearGroupDataEvent();
}

// ---------------------------------------------------------------- Состояние

enum GroupDataStatus { initial, loading, loaded, error }

class GroupState extends Equatable {
  final GroupDataStatus status;
  final List<GroupMember> members;
  final List<GroupHomework> homework;
  final List<GroupMaterial> materials;
  final bool fromCache; // «Нет соединения. Показаны сохранённые данные»
  final bool uploading;
  final String? errorMessage;
  final String? successMessage;

  const GroupState({
    this.status = GroupDataStatus.initial,
    this.members = const [],
    this.homework = const [],
    this.materials = const [],
    this.fromCache = false,
    this.uploading = false,
    this.errorMessage,
    this.successMessage,
  });

  /// ДЗ, срок которых ещё не прошёл (с запасом в сутки).
  List<GroupHomework> get upcomingHomework =>
      homework.where((h) => h.dueDate.isAfter(DateTime.now().subtract(const Duration(days: 1)))).toList();

  GroupState copyWith({
    GroupDataStatus? status,
    List<GroupMember>? members,
    List<GroupHomework>? homework,
    List<GroupMaterial>? materials,
    bool? fromCache,
    bool? uploading,
    String? errorMessage,
    String? successMessage,
  }) {
    return GroupState(
      status: status ?? this.status,
      members: members ?? this.members,
      homework: homework ?? this.homework,
      materials: materials ?? this.materials,
      fromCache: fromCache ?? this.fromCache,
      uploading: uploading ?? this.uploading,
      errorMessage: errorMessage,
      successMessage: successMessage,
    );
  }

  @override
  List<Object?> get props =>
      [status, members, homework, materials, fromCache, uploading, errorMessage, successMessage];
}

// ---------------------------------------------------------------- Bloc

class GroupBloc extends Bloc<GroupEvent, GroupState> {
  final GroupRepository _repository;

  GroupBloc({required GroupRepository repository})
      : _repository = repository,
        super(const GroupState()) {
    on<LoadGroupDataEvent>(_onLoad);
    on<CreateGroupHomeworkEvent>(_onCreateHomework);
    on<DeleteGroupHomeworkEvent>(_onDeleteHomework);
    on<UploadMaterialEvent>(_onUpload);
    on<DeleteMaterialEvent>(_onDeleteMaterial);
    on<ClearGroupDataEvent>((_, emit) => emit(const GroupState()));
  }

  String _message(Object e) =>
      e is ApiException ? (e.isNetworkError ? 'Нет соединения с сервером' : e.message) : e.toString();

  Future<void> _onLoad(LoadGroupDataEvent event, Emitter<GroupState> emit) async {
    if (state.status == GroupDataStatus.initial) emit(state.copyWith(status: GroupDataStatus.loading));
    try {
      final members = await _repository.getMembers();
      final homework = await _repository.getHomework();
      final materials = await _repository.getMaterials();
      emit(state.copyWith(
        status: GroupDataStatus.loaded,
        members: members.data,
        homework: homework.data,
        materials: materials.data,
        fromCache: members.fromCache || homework.fromCache || materials.fromCache,
      ));
    } catch (e) {
      emit(state.copyWith(
        status: state.members.isEmpty ? GroupDataStatus.error : GroupDataStatus.loaded,
        errorMessage: _message(e),
      ));
    }
  }

  Future<void> _onCreateHomework(CreateGroupHomeworkEvent event, Emitter<GroupState> emit) async {
    try {
      await _repository.createHomework(
        title: event.title,
        subjectTitle: event.subjectTitle,
        description: event.description,
        dueDate: event.dueDate,
      );
      final homework = await _repository.getHomework();
      emit(state.copyWith(homework: homework.data, successMessage: 'ДЗ добавлено — группа получила уведомление в чате'));
    } catch (e) {
      emit(state.copyWith(errorMessage: _message(e)));
    }
  }

  Future<void> _onDeleteHomework(DeleteGroupHomeworkEvent event, Emitter<GroupState> emit) async {
    try {
      await _repository.deleteHomework(event.id);
      final homework = await _repository.getHomework();
      emit(state.copyWith(homework: homework.data, successMessage: 'ДЗ удалено'));
    } catch (e) {
      emit(state.copyWith(errorMessage: _message(e)));
    }
  }

  Future<void> _onUpload(UploadMaterialEvent event, Emitter<GroupState> emit) async {
    emit(state.copyWith(uploading: true));
    try {
      await _repository.uploadMaterial(bytes: event.bytes, fileName: event.fileName);
      final materials = await _repository.getMaterials();
      emit(state.copyWith(uploading: false, materials: materials.data, successMessage: 'Файл загружен'));
    } catch (e) {
      emit(state.copyWith(uploading: false, errorMessage: _message(e)));
    }
  }

  Future<void> _onDeleteMaterial(DeleteMaterialEvent event, Emitter<GroupState> emit) async {
    try {
      await _repository.deleteMaterial(event.id);
      final materials = await _repository.getMaterials();
      emit(state.copyWith(materials: materials.data, successMessage: 'Материал удалён'));
    } catch (e) {
      emit(state.copyWith(errorMessage: _message(e)));
    }
  }
}
