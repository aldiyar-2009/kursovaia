import 'package:flutter/material.dart';
import 'package:studyplan/core/theme/theme_ext.dart';
import 'package:studyplan/core/widgets/ui/content_column.dart';

/// Strip above every tab while the app runs without a real account: guest
/// mode offers sign-in and demo mode, demo mode reminds that the data is
/// sample data. It spans the whole width, keeps its text in the content
/// column and can be hidden with [onDismiss].
class AccountBanner extends StatelessWidget {
  final String title;
  final String? message;

  /// Primary and secondary actions; omitted when null.
  final String? primaryLabel;
  final VoidCallback? onPrimary;
  final String? secondaryLabel;
  final VoidCallback? onSecondary;

  /// Shows a spinner instead of the primary button (demo account requested).
  final bool busy;

  /// Shows a close button; the owner decides how long the banner stays away.
  final VoidCallback? onDismiss;

  const AccountBanner({
    super.key,
    required this.title,
    this.message,
    this.primaryLabel,
    this.onPrimary,
    this.secondaryLabel,
    this.onSecondary,
    this.busy = false,
    this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final buttonStyle = ButtonStyle(
      visualDensity: VisualDensity.compact,
      minimumSize: const WidgetStatePropertyAll(Size(44, 36)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12),
      ),
      textStyle: WidgetStatePropertyAll(context.text.labelMedium),
    );
    final hasActions = (secondaryLabel != null && onSecondary != null) ||
        (primaryLabel != null && onPrimary != null);
    return Material(
      color: p.warningMuted,
      child: SafeArea(
        bottom: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: p.border)),
          ),
          child: ContentColumn(
            padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    runSpacing: 2,
                    spacing: 8,
                    children: [
                      ConstrainedBox(
                        // Without buttons the text may use the whole row.
                        constraints: BoxConstraints(
                          maxWidth: hasActions ? 520 : double.infinity,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: context.text.labelLarge),
                            if (message != null)
                              Text(
                                message!,
                                style: context.text.bodySmall!.copyWith(
                                  color: p.textSecondary,
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (hasActions)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (secondaryLabel != null && onSecondary != null)
                              TextButton(
                                key: const ValueKey('account_banner_secondary'),
                                style: buttonStyle.copyWith(
                                  foregroundColor: WidgetStatePropertyAll(
                                    p.textPrimary,
                                  ),
                                ),
                                onPressed: busy ? null : onSecondary,
                                child: Text(secondaryLabel!),
                              ),
                            if (primaryLabel != null && onPrimary != null)
                              busy
                                  ? const Padding(
                                      padding:
                                          EdgeInsets.symmetric(horizontal: 20),
                                      child: SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    )
                                  : FilledButton(
                                      key: const ValueKey(
                                        'account_banner_primary',
                                      ),
                                      style: buttonStyle,
                                      onPressed: onPrimary,
                                      child: Text(primaryLabel!),
                                    ),
                          ],
                        ),
                    ],
                  ),
                ),
                if (onDismiss != null)
                  IconButton(
                    key: const ValueKey('account_banner_dismiss'),
                    tooltip:
                        MaterialLocalizations.of(context).closeButtonTooltip,
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close, size: 18, color: p.textSecondary),
                    onPressed: onDismiss,
                  )
                else
                  const SizedBox(width: 12),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
