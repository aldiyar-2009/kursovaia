import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:studyplan/core/database/app_database.dart';
import 'package:studyplan/core/network/api_client.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_text_field.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';
import 'package:studyplan/core/widgets/ui/empty_state.dart';
import 'package:studyplan/core/widgets/ui/filter_chips.dart';
import 'package:studyplan/core/widgets/ui/list_row.dart';
import 'package:studyplan/core/widgets/ui/section_header.dart';
import 'package:studyplan/core/widgets/ui/segmented_toggle.dart';
import 'package:studyplan/features/group/data/group_repository.dart';
import 'package:studyplan/features/group/presentation/widgets/group_forms.dart';
import 'package:studyplan/features/materials/data/group_material.dart';
import 'package:studyplan/features/materials/data/materials_repository.dart';
import 'package:studyplan/features/materials/presentation/widgets/material_sheet.dart';
import 'package:studyplan/features/materials/presentation/widgets/upload_material_sheet.dart';
import 'package:studyplan/features/materials/presentation/widgets/upload_version_sheet.dart';
import 'package:studyplan/l10n/generated/app_localizations.dart';

export 'package:studyplan/features/materials/presentation/widgets/material_sheet.dart'
    show formatFileSize;
import 'package:url_launcher/url_launcher.dart';

/// Opens [url] outside the app; returns false when it could not.
typedef OpenUrlFn = Future<bool> Function(Uri url);

Future<bool> _openExternal(Uri url) =>
    launchUrl(url, mode: LaunchMode.externalApplication);

/// Materials: files shared with the group (server) and course materials
/// imported from LMS (drift).
class MaterialsScreen extends StatefulWidget {
  final AppDatabase db;
  final ApiClient apiClient;
  final String userId;

  /// The user's group id; null shows the join / create empty state.
  final String? groupId;

  /// Called after the user joins or creates a group from this screen.
  final ValueChanged<Map<String, dynamic>?>? onGroupChanged;

  /// 0 — group, 1 — LMS.
  final int initialTab;

  /// URL opener for LMS materials; the external browser by default.
  final OpenUrlFn? openUrl;

  /// False in the college edition: only group materials, no LMS tab.
  final bool showLms;

  /// File picker for a new version; the system picker by default.
  final PickFileFn? pickFile;

  const MaterialsScreen({
    super.key,
    required this.db,
    required this.apiClient,
    required this.userId,
    this.groupId,
    this.onGroupChanged,
    this.initialTab = 0,
    this.openUrl,
    this.showLms = true,
    this.pickFile,
  });

  @override
  State<MaterialsScreen> createState() => _MaterialsScreenState();
}

class _MaterialsScreenState extends State<MaterialsScreen> {
  late int _tab = widget.showLms ? widget.initialTab.clamp(0, 1) : 0;
  late String? _groupId = widget.groupId;
  final _groupTabKey = GlobalKey<_GroupMaterialsTabState>();

  void _onGroupChanged(Map<String, dynamic>? group) {
    setState(() => _groupId = group?['id'] as String?);
    widget.onGroupChanged?.call(group);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final canUpload = _tab == 0 && _groupId != null;
    return Scaffold(
      appBar: ContentAppBar(
        title: Text(l10n.group_materialsTitle),
        actions: [
          if (canUpload)
            IconButton(
              tooltip: l10n.group_materialsUpload,
              icon: const Icon(Icons.upload_file_outlined),
              onPressed: () => _groupTabKey.currentState?.upload(),
            ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showLms)
            ContentColumn(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: SegmentedToggle<int>(
                key: const ValueKey('materials_tabs'),
                expand: true,
                segments: [
                  (0, l10n.group_materialsTabGroup),
                  (1, l10n.group_materialsTabLms),
                ],
                value: _tab,
                onChanged: (tab) => setState(() => _tab = tab),
              ),
            ),
          Expanded(
            // IndexedStack keeps the group list (and its key for the upload
            // action) alive while the LMS tab is shown.
            child: IndexedStack(
              index: _tab,
              children: [
                _GroupMaterialsTab(
                  key: _groupTabKey,
                  db: widget.db,
                  apiClient: widget.apiClient,
                  userId: widget.userId,
                  groupId: _groupId,
                  onGroupChanged: _onGroupChanged,
                  pickFile: widget.pickFile ?? defaultPickFile,
                ),
                _LmsMaterialsTab(
                  db: widget.db,
                  userId: widget.userId,
                  openUrl: widget.openUrl ?? _openExternal,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Lower case, `ё` → `е`, whitespace collapsed (same rule as the server).
String _normalize(String s) =>
    s.toLowerCase().replaceAll('ё', 'е').replaceAll(RegExp(r'\s+'), ' ').trim();

// ---------------------------------------------------------------- group tab

class _GroupMaterialsTab extends StatefulWidget {
  final AppDatabase db;
  final ApiClient apiClient;
  final String userId;
  final String? groupId;
  final ValueChanged<Map<String, dynamic>?> onGroupChanged;
  final PickFileFn pickFile;

  const _GroupMaterialsTab({
    super.key,
    required this.db,
    required this.apiClient,
    required this.userId,
    required this.groupId,
    required this.onGroupChanged,
    required this.pickFile,
  });

  @override
  State<_GroupMaterialsTab> createState() => _GroupMaterialsTabState();
}

class _GroupMaterialsTabState extends State<_GroupMaterialsTab> {
  /// Pause after the last keystroke before asking the server.
  static const _searchDelay = Duration(milliseconds: 400);

  late final MaterialsRepository _repo = MaterialsRepository(widget.apiClient);
  late final GroupRepository _groups = GroupRepository(widget.apiClient);
  final _searchController = TextEditingController();
  List<GroupMaterial>? _items;
  MaterialsFailure? _error;
  String? _subject;
  final Set<String> _busyIds = {};

  Timer? _searchTimer;

  /// Query the results below belong to (trimmed); null — no search.
  String? _query;
  List<MaterialSearchHit>? _hits;
  bool _searchOffline = false;
  bool _searchFailed = false;

  @override
  void initState() {
    super.initState();
    _load(useCache: true);
  }

  @override
  void didUpdateWidget(covariant _GroupMaterialsTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groupId != widget.groupId) {
      _items = null;
      _subject = null;
      _clearSearch();
      _load(useCache: true);
    }
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool useCache = false}) async {
    final groupId = widget.groupId;
    if (groupId == null) return;
    setState(() {
      _error = null;
    });
    if (useCache && _items == null) {
      final cached = await _repo.loadCached(groupId);
      if (!mounted) return;
      if (cached != null) setState(() => _items = cached);
    }
    try {
      final fresh = await _repo.fetch(groupId);
      if (!mounted) return;
      setState(() {
        _items = fresh;
        if (_subject != null && !fresh.any((m) => m.subjectTitle == _subject)) {
          _subject = null;
        }
      });
    } on MaterialsException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.failure;
      });
    }
  }

  // ------------------------------------------------------------ search

  void _clearSearch() {
    _searchTimer?.cancel();
    _searchController.clear();
    _query = null;
    _hits = null;
    _searchOffline = false;
    _searchFailed = false;
  }

  void _onSearchChanged(String text) {
    _searchTimer?.cancel();
    final q = text.trim();
    if (q.length < MaterialsRepository.searchMinLength) {
      if (_query != null) setState(_clearSearchResults);
      return;
    }
    _searchTimer = Timer(_searchDelay, () => _search(q));
  }

  void _clearSearchResults() {
    _query = null;
    _hits = null;
    _searchOffline = false;
    _searchFailed = false;
  }

  Future<void> _search(String q) async {
    final query = q.length > MaterialsRepository.searchMaxLength
        ? q.substring(0, MaterialsRepository.searchMaxLength)
        : q;
    setState(() {
      _query = query;
      _searchFailed = false;
    });
    try {
      final hits = await _repo.search(query);
      if (!mounted || _query != query) return;
      setState(() {
        _hits = hits;
        _searchOffline = false;
      });
    } on MaterialsException catch (e) {
      if (!mounted || _query != query) return;
      setState(() {
        if (e.failure == MaterialsFailure.offline) {
          // Without a connection only titles of the saved list are searched.
          _searchOffline = true;
          _hits = _searchTitles(query);
        } else {
          _searchFailed = true;
          _hits = const [];
        }
      });
    }
  }

  List<MaterialSearchHit> _searchTitles(String query) {
    final words = _normalize(query).split(' ').where((w) => w.isNotEmpty);
    return [
      for (final m in _items ?? const <GroupMaterial>[])
        if (words.every(
          (w) => _normalize('${m.title} ${m.subjectTitle ?? ''}').contains(w),
        ))
          MaterialSearchHit(material: m),
    ];
  }

  // ------------------------------------------------------------ actions

  void _snack(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> upload() async {
    final l10n = context.l10n;
    final PlatformFile? file;
    try {
      file = await FilePicker.pickFile();
    } catch (_) {
      _snack(l10n.group_materialsUploadFailed);
      return;
    }
    if (file == null || !mounted) return;
    final uploaded = await showUploadMaterialSheet(
      context,
      db: widget.db,
      userId: widget.userId,
      repository: _repo,
      file: file,
    );
    if (uploaded == true && mounted) {
      _snack(l10n.group_materialsUploadDone);
      _load();
    }
  }

  Future<void> _open(GroupMaterial m) async {
    final l10n = context.l10n;
    final result = await showMaterialSheet(
      context,
      repository: _repo,
      material: m,
      userId: widget.userId,
      pickFile: widget.pickFile,
    );
    if (!mounted) return;
    if (result == MaterialSheetResult.deleted) {
      setState(() {
        _items = _items?.where((x) => x.id != m.id).toList();
        _hits = _hits?.where((h) => h.material.id != m.id).toList();
      });
      _snack(l10n.group_materialsDeleteDone);
    }
    // A new version may have been uploaded even when the sheet was swiped away.
    _load();
  }

  Future<void> _download(GroupMaterial m) async {
    if (_busyIds.contains(m.id)) return;
    setState(() => _busyIds.add(m.id));
    await saveMaterialFile(
      context,
      _repo,
      filePath: m.filePath,
      fileName: m.fileName.isEmpty ? m.title : m.fileName,
    );
    if (mounted) setState(() => _busyIds.remove(m.id));
  }

  Future<void> _delete(GroupMaterial m) async {
    final l10n = context.l10n;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.group_materialsDeleteConfirmTitle),
        content: Text(l10n.group_materialsDeleteConfirmMessage(m.title)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.common_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: context.palette.danger,
            ),
            child: Text(l10n.group_materialsDelete),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _repo.delete(m.id);
      if (!mounted) return;
      setState(() => _items = _items?.where((x) => x.id != m.id).toList());
      _snack(l10n.group_materialsDeleteDone);
      _load();
    } on MaterialsException {
      if (mounted) _snack(l10n.group_materialsDeleteFailed);
    }
  }

  Future<void> _joinOrCreate({required bool create}) async {
    final pending = create
        ? null
        : await GroupRepository.takePendingInviteCode();
    if (!mounted) return;
    final result = create
        ? await showCreateGroupSheet(context, _groups)
        : await showJoinGroupSheet(context, _groups, initialCode: pending);
    if (result?.group != null) widget.onGroupChanged(result!.group);
  }

  // ------------------------------------------------------------ build

  String _rowSubtitle(AppLocalizations l10n, String locale, GroupMaterial m) =>
      [
        ?m.subjectTitle,
        if (m.uploaderName.isNotEmpty) m.uploaderName,
        if (m.versionCount > 1)
          l10n.group_materialsVersionLabel('${m.versionCount}'),
        formatFileSize(l10n, locale, m.fileSize),
      ].join(' · ');

  Widget _materialRow(AppLocalizations l10n, String locale, GroupMaterial m) {
    return ListRow(
      key: ValueKey('material_${m.id}'),
      title: m.title.isEmpty ? m.fileName : m.title,
      subtitle: _rowSubtitle(l10n, locale, m),
      leading: const Icon(Icons.description_outlined),
      onTap: () => _open(m),
      trailing: _busyIds.contains(m.id)
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : _MaterialMenu(
              canDelete: m.uploaderId == widget.userId,
              onDownload: () => _download(m),
              onDelete: () => _delete(m),
            ),
    );
  }

  Widget _hitRow(AppLocalizations l10n, String locale, MaterialSearchHit hit) {
    final m = hit.material;
    final place = locationLabel(l10n, hit.locationKind, hit.location);
    final subtitle = _searchOffline || hit.snippet == null
        ? _rowSubtitle(l10n, locale, m)
        : [?place, hit.snippet!].join(' · ');
    return ListRow(
      key: ValueKey('hit_${m.id}'),
      title: m.title.isEmpty ? m.fileName : m.title,
      subtitle: subtitle,
      leading: Icon(
        hit.matchedIn == 'content'
            ? Icons.find_in_page_outlined
            : Icons.description_outlined,
      ),
      onTap: () => _open(m),
    );
  }

  Widget _searchField(AppLocalizations l10n) {
    return AppTextField(
      key: const ValueKey('materials_search'),
      controller: _searchController,
      hint: l10n.group_materialsSearchHint,
      textInputAction: TextInputAction.search,
      onChanged: _onSearchChanged,
      onSubmitted: (text) {
        final q = text.trim();
        if (q.length < MaterialsRepository.searchMinLength) return;
        _searchTimer?.cancel();
        _search(q);
      },
      suffix: ListenableBuilder(
        listenable: _searchController,
        builder: (context, _) => _searchController.text.isEmpty
            ? const Icon(Icons.search)
            : IconButton(
                tooltip: l10n.group_materialsSearchClear,
                icon: const Icon(Icons.close),
                onPressed: () => setState(_clearSearch),
              ),
      ),
    );
  }

  List<Widget> _searchResults(
    AppLocalizations l10n,
    String locale,
    Widget Function(Widget) padded,
  ) {
    final hits = _hits;
    final quiet = context.text.bodySmall!.copyWith(
      color: context.palette.textSecondary,
    );
    return [
      if (_searchOffline)
        padded(
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(l10n.group_materialsSearchOffline, style: quiet),
          ),
        ),
      if (hits == null)
        const Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        )
      else if (hits.isEmpty)
        padded(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Text(
              _searchFailed
                  ? l10n.group_materialsSearchFailed
                  : l10n.group_materialsSearchEmpty,
              textAlign: TextAlign.center,
              style: quiet,
            ),
          ),
        )
      else
        padded(
          ListGroup(
            children: [for (final h in hits) _hitRow(l10n, locale, h)],
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;

    if (widget.groupId == null) {
      return GroupJoinEmptyState(
        title: l10n.group_materialsNoGroupTitle,
        message: l10n.group_materialsNoGroupMessage,
        onJoin: () => _joinOrCreate(create: false),
        onCreate: () => _joinOrCreate(create: true),
      );
    }

    final items = _items;
    if (items == null) {
      if (_error != null) {
        return _LoadError(
          message: _error == MaterialsFailure.offline
              ? l10n.group_errorOffline
              : l10n.group_materialsLoadFailed,
          onRetry: _load,
        );
      }
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }

    if (items.isEmpty && _error == null) {
      return RefreshIndicator(
        onRefresh: _load,
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            child: SizedBox(
              height: constraints.maxHeight,
              child: EmptyState(
                title: l10n.group_materialsEmptyTitle,
                message: l10n.group_materialsEmptyMessage,
                actionLabel: l10n.group_materialsUpload,
                onAction: upload,
              ),
            ),
          ),
        ),
      );
    }

    final subjects = {
      for (final m in items)
        if (m.subjectTitle != null) m.subjectTitle!,
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final visible = _subject == null
        ? items
        : items.where((m) => m.subjectTitle == _subject).toList();
    final locale = Localizations.localeOf(context).toString();
    final searching = _query != null;

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final inset = contentInset(constraints.maxWidth);
          Widget padded(Widget child) => Padding(
            padding: EdgeInsets.symmetric(horizontal: inset),
            child: child,
          );
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(top: 8, bottom: 32),
            children: [
              if (_error != null) ...[
                padded(
                  _InlineNotice(
                    message: l10n.group_materialsOfflineCached,
                    onRetry: _load,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              padded(_searchField(l10n)),
              const SizedBox(height: 12),
              if (searching)
                ..._searchResults(l10n, locale, padded)
              else ...[
                if (subjects.isNotEmpty) ...[
                  // Full width so the chips scroll edge to edge; the first chip
                  // still starts at the content column's edge.
                  FilterChipsRow<String?>(
                    key: const ValueKey('materials_subjects'),
                    horizontalPadding: inset,
                    items: [
                      (null, l10n.group_materialsFilterAll),
                      for (final s in subjects) (s, s),
                    ],
                    value: _subject,
                    onChanged: (s) => setState(() => _subject = s),
                  ),
                  const SizedBox(height: 12),
                ],
                if (visible.isNotEmpty)
                  padded(
                    ListGroup(
                      children: [
                        for (final m in visible) _materialRow(l10n, locale, m),
                      ],
                    ),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

enum _MaterialAction { download, delete }

class _MaterialMenu extends StatelessWidget {
  final bool canDelete;
  final VoidCallback onDownload;
  final VoidCallback onDelete;

  const _MaterialMenu({
    required this.canDelete,
    required this.onDownload,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return PopupMenuButton<_MaterialAction>(
      icon: const Icon(Icons.more_horiz),
      onSelected: (action) => switch (action) {
        _MaterialAction.download => onDownload(),
        _MaterialAction.delete => onDelete(),
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: _MaterialAction.download,
          child: Text(l10n.group_materialsDownload),
        ),
        if (canDelete)
          PopupMenuItem(
            value: _MaterialAction.delete,
            child: Text(
              l10n.group_materialsDelete,
              style: TextStyle(color: context.palette.danger),
            ),
          ),
      ],
    );
  }
}

/// Quiet one-line notice above content that could not be refreshed.
class _InlineNotice extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _InlineNotice({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(message, style: context.text.bodySmall)),
        TextButton(onPressed: onRetry, child: Text(context.l10n.common_retry)),
      ],
    );
  }
}

/// Centered message with a retry button when nothing could be loaded.
class _LoadError extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _LoadError({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message,
              textAlign: TextAlign.center,
              style: context.text.bodyMedium!.copyWith(
                color: context.palette.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onRetry,
              child: Text(context.l10n.common_retry),
            ),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ LMS tab

class _LmsMaterialsTab extends StatelessWidget {
  final AppDatabase db;
  final String userId;
  final OpenUrlFn openUrl;

  const _LmsMaterialsTab({
    required this.db,
    required this.userId,
    required this.openUrl,
  });

  String _typeLabel(AppLocalizations l10n, String type) => switch (type) {
    'file' => l10n.group_materialsTypeFile,
    'folder' => l10n.group_materialsTypeFolder,
    'url' => l10n.group_materialsTypeUrl,
    'page' => l10n.group_materialsTypePage,
    _ => l10n.group_materialsTypeOther,
  };

  Future<void> _open(BuildContext context, String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.l10n.group_materialsLmsOpenFailed;
    final uri = Uri.tryParse(url);
    var ok = false;
    if (uri != null) {
      try {
        ok = await openUrl(uri);
      } catch (_) {
        ok = false;
      }
    }
    if (!ok) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(failed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return StreamBuilder<List<LmsMaterial>>(
      stream: db.lmsDao.watchMaterials(userId),
      builder: (context, snapshot) {
        final items = snapshot.data;
        if (items == null) {
          return const Center(child: CircularProgressIndicator(strokeWidth: 2));
        }
        if (items.isEmpty) {
          return EmptyState(
            title: l10n.group_materialsLmsEmptyTitle,
            // The LMS import needs a webview, which the web build lacks.
            message: kIsWeb
                ? l10n.group_materialsLmsEmptyMessageWeb
                : l10n.group_materialsLmsEmptyMessage,
          );
        }
        final byCourse = <String, List<LmsMaterial>>{};
        for (final m in items) {
          final course = m.courseTitle?.trim();
          byCourse
              .putIfAbsent(
                course == null || course.isEmpty
                    ? l10n.group_materialsLmsNoCourse
                    : course,
                () => [],
              )
              .add(m);
        }
        return LayoutBuilder(
          builder: (context, constraints) => ListView(
            padding: contentPadding(constraints.maxWidth, bottom: 32),
            children: [
              for (final entry in byCourse.entries) ...[
                SectionHeader(entry.key),
                ListGroup(
                  children: [
                    for (final m in entry.value)
                      ListRow(
                        title: m.title,
                        subtitle: [
                          _typeLabel(l10n, m.materialType),
                          if ((m.sectionTitle ?? '').trim().isNotEmpty)
                            m.sectionTitle!.trim(),
                        ].join(' · '),
                        trailing: m.url == null
                            ? null
                            : const Icon(Icons.open_in_new, size: 18),
                        // A row without a link still answers a tap.
                        onTap: m.url == null
                            ? () => ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(SnackBar(
                                  content: Text(l10n.group_materialsLmsNoLink),
                                ))
                            : () => _open(context, m.url!),
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
