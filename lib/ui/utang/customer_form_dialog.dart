import 'package:flutter/material.dart';

import '../../domain/utang/customer.dart';
import '../../domain/utang/customer_controller.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Add or edit a utang customer. Returns the saved customer, or null when
/// cancelled.
Future<Customer?> showCustomerFormDialog(
  BuildContext context, {
  Customer? customer,
}) {
  return showDialog<Customer>(
    context: context,
    builder: (_) => _CustomerFormDialog(customer: customer),
  );
}

class _CustomerFormDialog extends StatefulWidget {
  const _CustomerFormDialog({this.customer});

  final Customer? customer;

  @override
  State<_CustomerFormDialog> createState() => _CustomerFormDialogState();
}

class _CustomerFormDialogState extends State<_CustomerFormDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  bool _saving = false;

  bool get _isEdit => widget.customer != null;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.customer?.name ?? '');
    _phoneController = TextEditingController(
      text: widget.customer?.phone ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showToast(context, 'Please enter customer name');
      return;
    }
    setState(() => _saving = true);
    try {
      final controller = CustomerController.instance;
      final existing = widget.customer;
      Customer? saved;
      if (existing == null) {
        saved = await controller.addCustomer(name, _phoneController.text);
      } else {
        existing.name = name;
        existing.phone = _phoneController.text.trim();
        final ok = await controller.updateCustomer(existing);
        if (ok) saved = existing;
      }
      if (!mounted) return;
      if (saved != null) {
        Navigator.of(context).pop(saved);
      } else {
        setState(() => _saving = false);
        showToast(context, 'Could not save the customer');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      showToast(context, 'Could not save the customer');
    }
  }

  Widget _label(AppSurface surface, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.7,
          color: surface.muted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const IconBadge(
                    icon: Icons.person_rounded,
                    color: AppColors.amber,
                    size: 46,
                    radius: 14,
                    gradient: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _isEdit ? 'Edit Customer' : 'Add Customer',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _isEdit
                              ? 'Update utang account details'
                              : 'New utang (credit) account',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: surface.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: surface.muted),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _label(surface, 'Customer Name'),
              TextField(
                controller: _nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                style: TextStyle(fontSize: 15, color: surface.text),
                decoration: surface.inputDecoration(
                  hint: 'e.g. Aling Nena',
                  icon: Icons.person_rounded,
                ),
                onSubmitted: (_) => _save(),
              ),
              const SizedBox(height: 14),
              _label(surface, 'Phone Number (optional)'),
              TextField(
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                style: TextStyle(fontSize: 15, color: surface.text),
                decoration: surface.inputDecoration(
                  hint: '09xx xxx xxxx',
                  icon: Icons.phone_rounded,
                ),
              ),
              const SizedBox(height: 20),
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
                      label: _isEdit ? 'SAVE' : 'ADD',
                      icon: Icons.check_rounded,
                      color: AppColors.amber,
                      height: 48,
                      onPressed: _saving ? null : _save,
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
