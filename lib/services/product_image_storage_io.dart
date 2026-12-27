import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Copies a picked image into `<app support dir>/products/prod_<millis>.jpg`
/// and returns its absolute path, or null when it could not be saved.
Future<String?> saveProductImage(XFile file) async {
  try {
    final supportDir = await getApplicationSupportDirectory();
    final folder = Directory(p.join(supportDir.path, 'products'));
    if (!await folder.exists()) await folder.create(recursive: true);
    final fileName = 'prod_${DateTime.now().millisecondsSinceEpoch}.jpg';
    final dest = File(p.join(folder.path, fileName));
    await dest.writeAsBytes(await file.readAsBytes(), flush: true);
    return dest.path;
  } catch (_) {
    return null;
  }
}
