import 'package:flutter/material.dart';

import 'common.dart';

/// Web build: local product photo files are not reachable, show the logo.
class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.imagePath,
    this.fit = BoxFit.cover,
  });

  final String imagePath;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => Image.asset(AppAssets.logo, fit: fit);
}
