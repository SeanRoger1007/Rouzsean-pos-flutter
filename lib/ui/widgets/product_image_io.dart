import 'dart:io';

import 'package:flutter/material.dart';

import 'common.dart';

/// Shows a product photo from disk when [imagePath] exists, otherwise the
/// store logo (like the original's `ic_launcher` fallback).
class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.imagePath,
    this.fit = BoxFit.cover,
  });

  final String imagePath;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final path = imagePath;
    if (path.isEmpty) return Image.asset(AppAssets.logo, fit: fit);
    return Image.file(
      File(path),
      fit: fit,
      errorBuilder: (_, _, _) => Image.asset(AppAssets.logo, fit: fit),
    );
  }
}
