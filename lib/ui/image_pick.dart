import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

class PickedImage {
  const PickedImage(this.path, this.aspect);
  final String path;

  /// Width divided by height.
  final double aspect;
}

/// Lets the user choose an image; null if they cancel.
typedef ImagePickFn = Future<PickedImage?> Function();

/// Reads an image file and works out its shape; null if it cannot be decoded.
typedef ImageLoadFn = Future<PickedImage?> Function(String path);

/// File types the image-occlusion editor accepts.
const imageExtensions = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};

/// The first path whose extension is a supported image type, ignoring case.
String? firstImagePath(Iterable<String> paths) {
  for (final p in paths) {
    final dot = p.lastIndexOf('.');
    if (dot != -1 &&
        dot > p.lastIndexOf('/') &&
        imageExtensions.contains(p.substring(dot + 1).toLowerCase())) {
      return p;
    }
  }
  return null;
}

Future<PickedImage?> loadPickedImage(String path) async {
  final bytes = await File(path).readAsBytes();
  final decoded = await decodeImageFromList(bytes);
  if (decoded.height == 0) return null;
  return PickedImage(path, decoded.width / decoded.height);
}

Future<PickedImage?> pickImageFromGallery() async {
  final file = await ImagePicker().pickImage(source: ImageSource.gallery);
  if (file == null) return null;
  return loadPickedImage(file.path);
}

/// For dropped files: reads the image straight away and keeps a private copy
/// in the app's temp folder. A sandboxed app (macOS) is only guaranteed access
/// to a dropped file at the moment of the drop, not when the card is saved.
Future<PickedImage?> stageDroppedImage(String path) async {
  final bytes = await File(path).readAsBytes();
  final decoded = await decodeImageFromList(bytes);
  if (decoded.height == 0) return null;
  final dot = path.lastIndexOf('.');
  final ext = dot == -1 ? '' : path.substring(dot);
  final dir = await getTemporaryDirectory();
  final staged = File(
    '${dir.path}/drop_${DateTime.now().microsecondsSinceEpoch}$ext',
  );
  await staged.writeAsBytes(bytes);
  return PickedImage(staged.path, decoded.width / decoded.height);
}
