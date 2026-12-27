import 'package:flutter/material.dart';

import '../../domain/inventory/inventory.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Shows the "new category" dialog (name, emoji, colour). Returns true when a
/// category was added.
Future<bool?> showAddCategoryDialog(BuildContext context) {
  return showDialog<bool>(
    context: context,
    builder: (_) => const AddCategoryDialog(),
  );
}

/// Port of `AddCategoryDialogFragment`.
class AddCategoryDialog extends StatefulWidget {
  const AddCategoryDialog({super.key});

  static const List<String> colors = [
    '#F44336',
    '#E91E63',
    '#9C27B0',
    '#673AB7',
    '#3F51B5',
    '#2196F3',
    '#03A9F4',
    '#00BCD4',
    '#009688',
    '#4CAF50',
    '#8BC34A',
    '#CDDC39',
    '#FFEB3B',
    '#FFC107',
    '#FF9800',
    '#FF5722',
  ];

  @override
  State<AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<AddCategoryDialog> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _iconController = TextEditingController();
  String _selectedColor = '#4CAF50';
  bool _busy = false;

  @override
  void dispose() {
    _nameController.dispose();
    _iconController.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_busy) return;
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      showToast(context, 'Please enter category name');
      return;
    }
    setState(() => _busy = true);
    try {
      await Inventory.instance.productCatalog.addCategory(
        name,
        color: _selectedColor,
        icon: _iconController.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _label(AppSurface surface, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: surface.muted,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);
    final selectedColor = parseHexColor(_selectedColor);
    final iconText = _iconController.text.trim();

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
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
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: AppGradients.forColor(selectedColor),
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: iconText.isNotEmpty
                        ? Text(iconText, style: const TextStyle(fontSize: 22))
                        : const Icon(
                            Icons.category_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'New Category',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Group products with a name, icon and color',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: surface.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _label(surface, 'Category Name'),
              TextField(
                controller: _nameController,
                autofocus: true,
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: surface.inputDecoration(
                  hint: 'e.g. Drinks',
                  icon: Icons.label_rounded,
                ),
              ),
              const SizedBox(height: 14),
              _label(surface, 'Category Icon (Emoji)'),
              TextField(
                controller: _iconController,
                onChanged: (_) => setState(() {}),
                style: TextStyle(color: surface.text, fontSize: 15),
                decoration: surface.inputDecoration(
                  hint: 'e.g. 🥤',
                  icon: Icons.emoji_emotions_rounded,
                ),
              ),
              const SizedBox(height: 14),
              _label(surface, 'Select Color'),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final hex in AddCategoryDialog.colors)
                    _colorDot(hex, hex == _selectedColor),
                ],
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _busy
                          ? null
                          : () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        foregroundColor: surface.muted,
                        side: BorderSide(color: surface.border),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                      child: const Text('CANCEL'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: PosButton(
                      label: 'Done',
                      color: AppColors.green,
                      height: 48,
                      icon: Icons.check_rounded,
                      onPressed: _busy ? null : _confirm,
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

  Widget _colorDot(String hex, bool selected) {
    final color = parseHexColor(hex);
    return GestureDetector(
      key: Key('category-color-$hex'),
      onTap: () => setState(() => _selectedColor = hex),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected ? Colors.white : Colors.transparent,
            width: 2.5,
          ),
          boxShadow: [
            if (selected)
              BoxShadow(
                color: color.withValues(alpha: 0.55),
                blurRadius: 10,
                spreadRadius: 1,
              ),
          ],
        ),
        child: selected
            ? const Icon(Icons.check_rounded, color: Colors.white, size: 18)
            : null,
      ),
    );
  }
}
