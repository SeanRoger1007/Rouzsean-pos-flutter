import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/security/pin_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Title shown at the top of the PIN prompt for [action].
String pinPromptTitle(PinAction action) => switch (action) {
  PinAction.voidRefund || PinAction.stockAdjust => 'Manager PIN Required',
  PinAction.restoreBackup ||
  PinAction.manageStaff ||
  PinAction.ownerSettings => 'Owner PIN Required',
  PinAction.closeShift => 'Staff PIN Required',
};

/// Shows the PIN prompt for [action] and returns the staff member or owner
/// whose PIN unlocked it, or null when cancelled. Returns a holder right away
/// (no dialog) when no configured PIN can unlock the action.
Future<PinHolder?> showPinPrompt(
  BuildContext context, {
  required PinAction action,
}) async {
  final controller = PinController.instance;
  if (!await controller.canSatisfy(action)) {
    return null;
  }
  if (!context.mounted) return null;
  return showDialog<PinHolder>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PinPromptDialog(action: action),
  );
}

/// Gate for protected actions: true when the action may continue, i.e. it is
/// not protected by any PIN or the right PIN was entered.
Future<bool> requirePin(BuildContext context, PinAction action) async {
  final controller = PinController.instance;
  if (!await controller.canSatisfy(action)) return true;
  if (!context.mounted) return false;
  final holder = await showDialog<PinHolder>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _PinPromptDialog(action: action),
  );
  return holder != null;
}

class _PinPromptDialog extends StatefulWidget {
  const _PinPromptDialog({required this.action});

  final PinAction action;

  @override
  State<_PinPromptDialog> createState() => _PinPromptDialogState();
}

class _PinPromptDialogState extends State<_PinPromptDialog> {
  final TextEditingController _pinController = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final pin = _pinController.text.trim();
    if (!PinController.isValidPin(pin)) {
      setState(() => _error = 'Enter the 4-digit PIN');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final holder = await PinController.instance.verify(pin, widget.action);
    if (!mounted) return;
    if (holder == null) {
      setState(() {
        _busy = false;
        _error = 'Incorrect PIN';
      });
      _pinController.clear();
      return;
    }
    Navigator.of(context).pop(holder);
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: surface.tint(AppColors.rose, 0.14),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.lock_rounded,
                    color: AppColors.rose,
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                pinPromptTitle(widget.action),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: surface.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Enter the ${widget.action.requirementLabel} to continue: '
                '${widget.action.label}.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: surface.muted),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('pin-field'),
                controller: _pinController,
                autofocus: true,
                obscureText: true,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                maxLength: 4,
                enabled: !_busy,
                style: TextStyle(
                  fontSize: 24,
                  letterSpacing: 10,
                  fontWeight: FontWeight.w800,
                  color: surface.text,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                decoration: surface
                    .inputDecoration(hint: '••••', icon: Icons.password_rounded)
                    .copyWith(counterText: ''),
                onSubmitted: (_) => _submit(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: surface.muted,
                        side: BorderSide(color: surface.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PosButton(
                      key: const Key('pin-submit'),
                      label: 'UNLOCK',
                      icon: Icons.lock_open_rounded,
                      color: AppColors.indigo,
                      height: 48,
                      onPressed: _busy ? null : _submit,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks for a new 4-digit PIN twice (enter + confirm). Returns the PIN or
/// null when cancelled.
Future<String?> showSetPinDialog(
  BuildContext context, {
  String title = 'Set Owner PIN',
  String positiveLabel = 'SAVE PIN',
}) {
  return showDialog<String>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _SetPinDialog(title: title, positiveLabel: positiveLabel),
  );
}

class _SetPinDialog extends StatefulWidget {
  const _SetPinDialog({required this.title, required this.positiveLabel});

  final String title;
  final String positiveLabel;

  @override
  State<_SetPinDialog> createState() => _SetPinDialogState();
}

class _SetPinDialogState extends State<_SetPinDialog> {
  final TextEditingController _newController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() {
    final pin = _newController.text.trim();
    final confirm = _confirmController.text.trim();
    if (!PinController.isValidPin(pin)) {
      setState(() => _error = 'PIN must be 4 digits');
      return;
    }
    if (pin != confirm) {
      setState(() => _error = 'PINs do not match');
      return;
    }
    Navigator.of(context).pop(pin);
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    InputDecoration decoration(String hint) => surface
        .inputDecoration(hint: hint, icon: Icons.password_rounded)
        .copyWith(counterText: '');
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 54,
                  height: 54,
                  decoration: BoxDecoration(
                    color: surface.tint(AppColors.rose, 0.14),
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Icon(
                    Icons.lock_rounded,
                    color: AppColors.rose,
                    size: 28,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                widget.title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: surface.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Choose a 4-digit PIN. You will need it for protected actions.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: surface.muted),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('pin-new-field'),
                controller: _newController,
                autofocus: true,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: decoration('New PIN'),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('pin-confirm-field'),
                controller: _confirmController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 4,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(4),
                ],
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: decoration('Confirm PIN'),
                onSubmitted: (_) => _submit(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Row(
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
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PosButton(
                      key: const Key('pin-save'),
                      label: widget.positiveLabel,
                      icon: Icons.check_rounded,
                      color: AppColors.indigo,
                      height: 48,
                      onPressed: _submit,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
