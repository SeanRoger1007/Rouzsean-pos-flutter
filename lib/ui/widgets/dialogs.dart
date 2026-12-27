import 'package:flutter/material.dart';

import '../theme.dart';
import 'common.dart';

Color _positiveColor(String label) {
  final lower = label.toLowerCase();
  if (lower.contains('delete') ||
      lower.contains('remove') ||
      lower.contains('quit') ||
      lower.contains('clear') ||
      lower.contains('restore') ||
      lower.contains('discard')) {
    return AppColors.red;
  }
  if (lower.contains('charge') ||
      lower.contains('save') ||
      lower.contains('add') ||
      lower.contains('register') ||
      lower.contains('done')) {
    return AppColors.green;
  }
  return AppColors.indigo;
}

IconData _positiveIcon(String label) {
  final lower = label.toLowerCase();
  if (lower.contains('delete') || lower.contains('remove')) {
    return Icons.delete_outline_rounded;
  }
  if (lower.contains('quit')) return Icons.power_settings_new_rounded;
  if (lower.contains('clear')) return Icons.remove_shopping_cart_rounded;
  if (lower.contains('charge')) return Icons.payments_rounded;
  if (lower.contains('restore')) return Icons.settings_backup_restore_rounded;
  return Icons.check_circle_outline_rounded;
}

Widget _dialogShell({
  required BuildContext context,
  required Color accent,
  required IconData icon,
  required String title,
  Widget? body,
  required Widget actions,
}) {
  final surface = AppSurface.of(context);
  return Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: surface.tint(accent, 0.14),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(icon, color: accent, size: 28),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w700,
                color: surface.text,
                height: 1.25,
              ),
            ),
            if (body != null) ...[const SizedBox(height: 10), body],
            const SizedBox(height: 24),
            actions,
          ],
        ),
      ),
    ),
  );
}

/// Two-button confirmation dialog. Returns true when the positive button is used.
Future<bool> showConfirmDialog(
  BuildContext context, {
  required String title,
  String? message,
  required String positiveLabel,
  String negativeLabel = 'Cancel',
  Color? positiveColor,
}) async {
  final accent = positiveColor ?? _positiveColor(positiveLabel);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final surface = AppSurface.of(ctx);
      return _dialogShell(
        context: ctx,
        accent: accent,
        icon: _positiveIcon(positiveLabel),
        title: title,
        body: message == null
            ? null
            : Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14.5,
                  color: surface.muted,
                  height: 1.45,
                ),
              ),
        actions: Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 48),
                  foregroundColor: surface.muted,
                  side: BorderSide(color: surface.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(negativeLabel),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: PosButton(
                label: positiveLabel,
                color: accent,
                height: 48,
                onPressed: () => Navigator.of(ctx).pop(true),
              ),
            ),
          ],
        ),
      );
    },
  );
  return result ?? false;
}

/// Single-button message dialog ("AlertDialog ... setPositiveButton('OK', null)").
Future<void> showMessageDialog(
  BuildContext context, {
  required String title,
  required String message,
  String buttonLabel = 'OK',
}) {
  final warning =
      title.contains('⚠') ||
      title.toLowerCase().contains('low stock') ||
      title.toLowerCase().contains('no stock');
  final accent = warning ? AppColors.amber : AppColors.indigo;
  final icon = warning
      ? Icons.warning_amber_rounded
      : Icons.info_outline_rounded;
  return showDialog<void>(
    context: context,
    builder: (ctx) {
      final surface = AppSurface.of(ctx);
      return _dialogShell(
        context: ctx,
        accent: accent,
        icon: icon,
        title: title,
        body: SingleChildScrollView(
          child: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14.5,
              color: surface.muted,
              height: 1.45,
            ),
          ),
        ),
        actions: PosButton(
          label: buttonLabel,
          color: accent,
          height: 48,
          onPressed: () => Navigator.of(ctx).pop(),
        ),
      );
    },
  );
}

/// One-field input dialog (used for adding categories / providers).
Future<String?> showTextInputDialog(
  BuildContext context, {
  required String title,
  String? hint,
  String? initialValue,
  required String positiveLabel,
  String negativeLabel = 'Cancel',
  TextInputType? keyboardType,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _TextInputDialog(
      title: title,
      hint: hint,
      initialValue: initialValue,
      positiveLabel: positiveLabel,
      negativeLabel: negativeLabel,
      keyboardType: keyboardType,
    ),
  );
}

/// Owns its controller so it is only disposed once the dialog route (including
/// its exit animation) is fully removed.
class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({
    required this.title,
    required this.hint,
    required this.initialValue,
    required this.positiveLabel,
    required this.negativeLabel,
    required this.keyboardType,
  });

  final String title;
  final String? hint;
  final String? initialValue;
  final String positiveLabel;
  final String negativeLabel;
  final TextInputType? keyboardType;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    return _dialogShell(
      context: context,
      accent: AppColors.indigo,
      icon: Icons.edit_note_rounded,
      title: widget.title,
      body: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboardType,
        decoration: InputDecoration(hintText: widget.hint),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 48),
                foregroundColor: surface.muted,
                side: BorderSide(color: surface.border),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(widget.negativeLabel),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: PosButton(
              label: widget.positiveLabel,
              color: AppColors.indigo,
              height: 48,
              onPressed: () => Navigator.of(context).pop(_controller.text),
            ),
          ),
        ],
      ),
    );
  }
}
