import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/common.dart';
import 'legal_content.dart';

/// Port of `SupportFragment`: Terms of use and Privacy policy rows.
class SupportPage extends StatelessWidget {
  const SupportPage({super.key});

  Future<void> _showLegal(BuildContext context, String title, String content) {
    return showDialog<void>(
      context: context,
      builder: (ctx) {
        final surface = AppSurface.of(ctx);
        return Dialog(
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 20,
            vertical: 24,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconBadge(
                        icon: title.toLowerCase().contains('privacy')
                            ? Icons.shield_rounded
                            : Icons.description_rounded,
                        color: AppColors.indigo,
                        size: 44,
                        radius: 14,
                        gradient: true,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w800,
                            color: surface.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Text(
                        content,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: surface.muted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  PosButton(
                    label: 'Close',
                    color: AppColors.indigo,
                    height: 46,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final surface = AppSurface.of(context);

    Widget option({
      required IconData icon,
      required Color color,
      required String label,
      required String subtitle,
      required VoidCallback onTap,
    }) {
      final radius = BorderRadius.circular(18);
      return Container(
        decoration: BoxDecoration(
          color: surface.card,
          borderRadius: radius,
          border: Border.all(color: surface.border),
          boxShadow: surface.shadow,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  IconBadge(
                    icon: icon,
                    color: color,
                    size: 40,
                    radius: 12,
                    gradient: true,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: TextStyle(
                            color: surface.text,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 12, color: surface.muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: surface.faint,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Material(
      color: surface.bg,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            option(
              icon: Icons.description_rounded,
              color: AppColors.indigo,
              label: 'Terms of use',
              subtitle: 'Rules for using Rouzsean POS',
              onTap: () =>
                  _showLegal(context, 'Terms of use', LegalContent.termsOfUse),
            ),
            const SizedBox(height: 10),
            option(
              icon: Icons.shield_rounded,
              color: AppColors.emerald,
              label: 'Privacy policy',
              subtitle: 'How your store data is handled',
              onTap: () => _showLegal(
                context,
                'Privacy policy',
                LegalContent.privacyPolicy,
              ),
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: AppGradients.dark,
                borderRadius: BorderRadius.circular(18),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.2),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const AppLogo(size: 36, radius: 9),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Rouzsean POS System',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Version 1.0.0 · Rouzsean Variety Store',
                          style: TextStyle(
                            color: Color(0xFFCBD5E1),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
