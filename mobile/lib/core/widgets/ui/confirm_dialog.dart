import 'package:flutter/material.dart';
import 'package:studyplan/core/theme/theme_ext.dart';

/// Asks before an action that deletes something or publishes it to the whole
/// group. Returns true only when the user confirmed.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: ctx.palette.textSecondary,
          ),
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(ctx.l10n.common_cancel),
        ),
        TextButton(
          key: const ValueKey('confirm_dialog_ok'),
          style: destructive
              ? TextButton.styleFrom(foregroundColor: ctx.palette.danger)
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result == true;
}
