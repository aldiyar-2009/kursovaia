import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:studyplan/core/theme/app_theme.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/app_sheet.dart';
import 'package:studyplan/core/widgets/ui/app_text_field.dart';

/// Limits enforced by the server (`auth.service.js`).
const int kMaxSkills = 10;
const int kMaxSkillLength = 32;

/// Skill tags stored in a `user_data` map.
List<String> skillsOf(Map<String, dynamic> user) =>
    ((user['skills'] as List?) ?? const []).whereType<String>().toList();

/// Bottom sheet that edits the user's skill tags. Returns the new list when
/// the user saves.
Future<List<String>?> showSkillsSheet(
  BuildContext context,
  List<String> initial,
) {
  return showAppSheetCustom<List<String>>(
    context,
    builder: (_) => _SkillsSheet(initial: initial),
  );
}

class _SkillsSheet extends StatefulWidget {
  final List<String> initial;

  const _SkillsSheet({required this.initial});

  @override
  State<_SkillsSheet> createState() => _SkillsSheetState();
}

class _SkillsSheetState extends State<_SkillsSheet> {
  late final List<String> _skills = [...widget.initial];
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  bool get _full => _skills.length >= kMaxSkills;

  void _add() {
    final skill = _input.text.trim();
    if (skill.isEmpty || _full) return;
    final known = _skills.any((s) => s.toLowerCase() == skill.toLowerCase());
    setState(() {
      if (!known) _skills.add(skill);
      _input.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final p = context.palette;
    return AppSheetLayout(
      title: l10n.profile_skillsTitle,
      primaryAction: FilledButton(
        onPressed: () {
          // A skill typed but not yet «added» is saved too.
          _add();
          Navigator.of(context).pop(List<String>.of(_skills));
        },
        child: Text(l10n.common_save),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.profile_skillsHint, style: context.text.bodySmall),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: AppTextField(
                  key: const ValueKey('skill_input'),
                  controller: _input,
                  label: l10n.profile_skillsAddLabel,
                  enabled: !_full,
                  inputFormatters: [
                    LengthLimitingTextInputFormatter(kMaxSkillLength),
                  ],
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _add(),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                key: const ValueKey('skill_add'),
                onPressed: _full ? null : _add,
                child: Text(l10n.profile_skillsAdd),
              ),
            ],
          ),
          const SizedBox(height: 6),
          // The field stops at the limit: say so up front.
          Text(
            l10n.profile_skillsMaxLength(kMaxSkillLength),
            style: context.text.bodySmall!.copyWith(color: p.textTertiary),
          ),
          if (_full) ...[
            const SizedBox(height: 8),
            Text(
              l10n.profile_skillsLimit(kMaxSkills),
              style: context.text.bodySmall,
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final skill in _skills)
                Container(
                  key: ValueKey('skill_$skill'),
                  padding: const EdgeInsetsDirectional.only(start: 10),
                  decoration: BoxDecoration(
                    color: p.surfaceMuted,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          skill,
                          style: context.text.bodyMedium,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      IconButton(
                        tooltip: l10n.profile_skillsRemove(skill),
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () => setState(() => _skills.remove(skill)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
