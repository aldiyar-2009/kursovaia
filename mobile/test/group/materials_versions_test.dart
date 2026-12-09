import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/features/materials/data/group_material.dart';
import 'package:studyplan/features/materials/presentation/screens/materials_screen.dart';
import 'package:studyplan/features/materials/presentation/widgets/upload_version_sheet.dart';

import 'group_test_utils.dart';

const _created = 1767225600000; // 2026-01-01

Map<String, dynamic> _material({
  required String id,
  required String title,
  String uploaderId = 'u2',
  int versionCount = 1,
  String textStatus = 'ready',
  String fileName = 'notes.pdf',
}) => {
  'id': id,
  'group_id': 'g1',
  'uploader_id': uploaderId,
  'uploader_name': 'Данияр',
  'subject_code': 'phys',
  'subject_title': 'Физика',
  'title': title,
  'file_name': fileName,
  'file_path': '00000000-0000-4000-8000-00000000000$id.pdf',
  'file_size': 2048,
  'file_type': 'pdf',
  'created_at': _created,
  'updated_at': _created,
  'version_count': versionCount,
  'current_version': versionCount,
  'text_status': textStatus,
};

Map<String, dynamic> _version(
  int no, {
  bool current = false,
  String? comment,
}) => {
  'id': 'v$no',
  'version_no': no,
  'file_name': 'lab_v$no.pdf',
  'file_path': '00000000-0000-4000-8000-0000000000v$no.pdf',
  'file_size': 1024 * no,
  'file_type': 'pdf',
  'uploader_id': no == 1 ? 'u2' : 'u3',
  'uploader_name': no == 1 ? 'Данияр' : 'Асель',
  'comment': comment,
  'created_at': _created + no * 3600000,
  'is_current': current,
};

Future<AppDatabase> _pump(
  WidgetTester tester,
  ApiClient api, {
  PickFileFn? pickFile,
}) async {
  usePhoneSize(tester);
  SharedPreferences.setMockInitialValues({});
  final db = AppDatabase(NativeDatabase.memory());
  await tester.pumpWidget(
    wrapApp(
      MaterialsScreen(
        db: db,
        apiClient: api,
        userId: 'u1',
        groupId: 'g1',
        pickFile: pickFile,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return db;
}

Future<void> _search(WidgetTester tester, String text) async {
  await tester.enterText(find.byKey(const ValueKey('materials_search')), text);
  await tester.pump(const Duration(milliseconds: 450));
  await tester.pumpAndSettle();
}

/// A picked file held in memory.
final class _MemoryFile extends PlatformFile {
  @override
  final String name;
  final Uint8List _bytes;

  _MemoryFile(this.name, List<int> bytes) : _bytes = Uint8List.fromList(bytes);

  @override
  Uri get uri => Uri.parse('memory:$name');

  @override
  get xFile => throw UnimplementedError();

  @override
  int? lengthSync() => _bytes.length;

  @override
  Future<int?> length() async => _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;

  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(_bytes);
}

void main() {
  test('a material from an old server has one version and no text status', () {
    final m = GroupMaterial.fromJson({
      'id': '1',
      'title': 'Старый',
      'uploader_id': 'u1',
      'file_name': 'a.pdf',
      'file_path': 'x.pdf',
      'created_at': 5,
    });
    expect(m.versionCount, 1);
    expect(m.updatedAt, 5);
    expect(m.textStatus, isNull);
    expect(m.textUnavailable, isFalse);
    final cached = GroupMaterial.fromJson(
      _material(id: '2', title: 'Новый', versionCount: 3, textStatus: 'failed'),
    );
    final back = GroupMaterial.fromJson(cached.toJson());
    expect(back.versionCount, 3);
    expect(back.textUnavailable, isTrue);
  });

  testWidgets('row shows the version number when there are several', (
    tester,
  ) async {
    final api = fakeApi({
      'GET /materials': (_) => {
        'materials': [
          _material(id: '1', title: 'Лабораторная 2', versionCount: 3),
          _material(id: '2', title: 'Конспект'),
        ],
      },
    });
    final db = await _pump(tester, api);

    expect(find.textContaining('версия 3'), findsOneWidget);
    expect(find.textContaining('версия 1'), findsNothing);

    await disposeWithDb(tester, db);
  });

  testWidgets('online search shows the snippet and the page', (tester) async {
    String? sentQuery;
    final api = fakeApi({
      'GET /materials': (_) => {
        'materials': [_material(id: '1', title: 'Лекции по физике')],
      },
      'GET /materials/search': (o) {
        sentQuery = o.queryParameters['q'] as String?;
        return {
          'results': [
            {
              'material': _material(id: '1', title: 'Лекции по физике'),
              'snippet': '…ёмкость конденсатора равна отношению заряда…',
              'location_kind': 'page',
              'location': 5,
              'matched_in': 'content',
            },
          ],
        };
      },
    });
    final db = await _pump(tester, api);

    await _search(tester, 'ёмкость');

    expect(sentQuery, 'ёмкость');
    expect(
      find.text('стр. 5 · …ёмкость конденсатора равна отношению заряда…'),
      findsOneWidget,
    );
    expect(find.text('Без сети ищем только по названиям'), findsNothing);

    // Clearing the query brings the list back.
    await tester.tap(find.byTooltip('Очистить поиск'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ёмкость конденсатора'), findsNothing);
    expect(find.text('Лекции по физике'), findsOneWidget);

    await disposeWithDb(tester, db);
  });

  testWidgets('one character does not search; nothing found is said', (
    tester,
  ) async {
    final log = <String>[];
    final api = fakeApi({
      'GET /materials': (_) => {
        'materials': [_material(id: '1', title: 'Лекции')],
      },
      'GET /materials/search': (_) => {'results': <Object>[]},
    }, log: log);
    final db = await _pump(tester, api);

    await _search(tester, 'я');
    expect(log.where((l) => l.contains('search')), isEmpty);

    await _search(tester, 'квант');
    expect(find.text('Ничего не найдено'), findsOneWidget);

    await disposeWithDb(tester, db);
  });

  testWidgets('offline search filters titles of the saved list', (
    tester,
  ) async {
    final api = fakeApi({
      'GET /materials': (_) => {
        'materials': [
          _material(id: '1', title: 'Ёмкость и заряд'),
          _material(id: '2', title: 'Механика'),
        ],
      },
      'GET /materials/search': (o) => throw offline(o),
    });
    final db = await _pump(tester, api);

    await _search(tester, 'емкость');

    expect(find.text('Без сети ищем только по названиям'), findsOneWidget);
    expect(find.text('Ёмкость и заряд'), findsOneWidget);
    expect(find.text('Механика'), findsNothing);

    await disposeWithDb(tester, db);
  });

  testWidgets('material sheet lists versions with comments', (tester) async {
    final api = fakeApi({
      'GET /materials': (_) => {
        'materials': [
          _material(
            id: '1',
            title: 'Лабораторная 2',
            versionCount: 2,
            textStatus: 'unsupported',
          ),
        ],
      },
      'GET /materials/1/versions': (_) => {
        'versions': [
          _version(2, current: true, comment: 'исправлены формулы'),
          _version(1),
        ],
      },
    });
    final db = await _pump(tester, api);

    await tester.tap(find.text('Лабораторная 2'));
    await tester.pumpAndSettle();

    expect(find.text('Версии'), findsOneWidget);
    expect(find.text('версия 2 · текущая'), findsOneWidget);
    expect(find.text('версия 1'), findsOneWidget);
    expect(find.textContaining('исправлены формулы'), findsOneWidget);
    expect(find.textContaining('Обновлено: Асель'), findsOneWidget);
    expect(
      find.text('Поиск по тексту для этого файла недоступен'),
      findsOneWidget,
    );
    expect(find.text('Скачать'), findsOneWidget);
    expect(find.text('Загрузить новую версию'), findsOneWidget);
    // Created by u2, viewed by u1: no delete.
    expect(find.byKey(const ValueKey('material_delete')), findsNothing);

    await disposeWithDb(tester, db);
  });

  testWidgets('uploads a new version with a comment', (tester) async {
    var versions = [_version(1, current: true)];
    Map<String, String>? sent;
    String? sentFile;
    final api = fakeApi({
      'GET /materials': (_) => {
        'materials': [
          _material(
            id: '1',
            title: 'Лабораторная 2',
            versionCount: versions.length,
          ),
        ],
      },
      'GET /materials/1/versions': (_) => {'versions': versions},
      'POST /materials/1/versions': (o) {
        final form = o.data as FormData;
        sent = {for (final f in form.fields) f.key: f.value};
        sentFile = form.files.single.value.filename;
        versions = [
          _version(2, current: true, comment: sent!['comment']),
          _version(1),
        ];
        return {
          'material': _material(
            id: '1',
            title: 'Лабораторная 2',
            versionCount: 2,
          ),
        };
      },
    });
    final db = await _pump(
      tester,
      api,
      pickFile: () async => _MemoryFile('lab_v2.pdf', [1, 2, 3]),
    );

    await tester.tap(find.text('Лабораторная 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('material_upload_version')));
    await tester.pumpAndSettle();

    expect(find.text('Новая версия'), findsOneWidget);
    expect(find.text('lab_v2.pdf'), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('version_comment')),
        matching: find.byType(TextField),
      ),
      'исправлены формулы',
    );
    await tester.tap(find.byKey(const ValueKey('version_submit')));
    await tester.pumpAndSettle();

    expect(sent, {'comment': 'исправлены формулы'});
    expect(sentFile, 'lab_v2.pdf');
    expect(find.text('Новая версия загружена'), findsOneWidget);
    expect(find.text('версия 2 · текущая'), findsOneWidget);

    // Closing the sheet refreshes the list: the row now says «версия 2».
    await tester.tap(find.byTooltip('Закрыть'));
    await tester.pumpAndSettle();
    expect(find.textContaining('версия 2'), findsOneWidget);

    await disposeWithDb(tester, db);
  });

  testWidgets('only the creator can delete, after confirming', (tester) async {
    var deleted = false;
    final api = fakeApi({
      'GET /materials': (_) => {
        'materials': [
          if (!deleted)
            _material(id: '1', title: 'Мой конспект', uploaderId: 'u1'),
        ],
      },
      'GET /materials/1/versions': (_) => {
        'versions': [_version(1, current: true)],
      },
      'DELETE /materials/1': (_) {
        deleted = true;
        return {'success': true};
      },
    });
    final db = await _pump(tester, api);

    await tester.tap(find.text('Мой конспект'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('material_delete')));
    await tester.tap(find.byKey(const ValueKey('material_delete')));
    await tester.pumpAndSettle();

    expect(find.text('Удалить материал?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('confirm_dialog_ok')));
    await tester.pumpAndSettle();

    expect(deleted, isTrue);
    expect(find.text('Материал удалён'), findsOneWidget);
    expect(find.text('Мой конспект'), findsNothing);

    await disposeWithDb(tester, db);
  });
}
