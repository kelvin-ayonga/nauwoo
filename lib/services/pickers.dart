import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';

/// Opens the system file chooser for files ending in [extensions]; null when
/// cancelled. A variable so tests can answer without a real dialog.
Future<String?> Function(List<String> extensions) pickFilePath =
    (extensions) async {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: extensions,
      );
      return files.isEmpty ? null : files.first.path;
    };

/// Opens the photo chooser; null when cancelled.
Future<String?> Function() pickPhotoPath = () async =>
    (await ImagePicker().pickImage(source: ImageSource.gallery))?.path;

/// File name without its folders.
String fileNameOf(String path) => path.split(RegExp(r'[\\/]')).last;

/// Asks where to save [bytes] as [fileName]; returns where it went, or null
/// when cancelled. A variable so tests can answer without a real dialog.
Future<String?> Function(String fileName, Uint8List bytes) saveFileBytes =
    (fileName, bytes) async {
      final uri = await FilePicker.saveFile(
        fileName: fileName,
        bytes: bytes,
        dialogTitle: 'Save deck file',
      );
      return uri == null
          ? null
          : (uri.scheme == 'file' ? uri.toFilePath() : fileName);
    };

/// Reads a whole file. A variable so tests can supply bytes.
Future<Uint8List> Function(String path) readFileBytes = (path) =>
    File(path).readAsBytes();
