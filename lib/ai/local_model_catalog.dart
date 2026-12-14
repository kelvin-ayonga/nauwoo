/// The on-device models Nauwoo can download.
///
/// Every URL, size and SHA-256 below was read from the Hugging Face API
/// (`/api/models/<repo>/tree/main`) on 2026-12-12 and is pinned to the commit
/// shown, so a later upload to the repo can never change what is installed.
/// ggml-org publishes Gemma 4 as Q4_0 (4-bit) with a Q8_0 multimodal
/// projector; there is no Q4_K_M build in these repos. All three are
/// Apache-2.0 and need no sign-in.
library;

import 'dart:math' as math;

/// One file of a model bundle.
class LocalModelFile {
  const LocalModelFile({
    required this.name,
    required this.url,
    required this.bytes,
    required this.sha256,
  });
  final String name;
  final Uri url;
  final int bytes;

  /// Lower-case hex.
  final String sha256;
}

enum LocalModelTier {
  compact('Compact'),
  balanced('Balanced'),
  pro('Pro');

  const LocalModelTier(this.label);
  final String label;
}

/// A text GGUF plus the projector GGUF that lets it read images and audio.
class LocalModel {
  const LocalModel({
    required this.id,
    required this.tier,
    required this.name,
    required this.blurb,
    required this.minRamGb,
    required this.weights,
    required this.projector,
  });

  /// Folder name under `nauwoo_models/`, and the route's model name.
  final String id;
  final LocalModelTier tier;

  /// For example "Gemma 4 E2B".
  final String name;

  /// Plain-language fit, for example "Fastest. Best for phones".
  final String blurb;

  /// Smallest physical RAM this is recommended for, in GB.
  final int minRamGb;
  final LocalModelFile weights;
  final LocalModelFile projector;

  List<LocalModelFile> get files => [weights, projector];
  int get totalBytes => weights.bytes + projector.bytes;

  /// Free space needed before a download starts: the `.part` files and the
  /// verified copies can briefly coexist, so twice the bundle.
  int get requiredFreeBytes => totalBytes * 2;
}

const _hf = 'https://huggingface.co/ggml-org';

LocalModelFile _file(
  String repo,
  String commit,
  String name,
  int bytes,
  String sha,
) => LocalModelFile(
  name: name,
  url: Uri.parse('$_hf/$repo/resolve/$commit/$name'),
  bytes: bytes,
  sha256: sha,
);

/// Smallest to largest.
final List<LocalModel> kLocalModels = [
  LocalModel(
    id: 'gemma-4-e2b',
    tier: LocalModelTier.compact,
    name: 'Gemma 4 E2B',
    blurb: 'Smallest and fastest. Fits phones and 8 GB laptops.',
    minRamGb: 0,
    weights: _file(
      'gemma-4-E2B-it-GGUF',
      '2a8538c2e2d4687953a86c422c7c623cfd022880',
      'gemma-4-E2B-it-Q4_0.gguf',
      2841481184,
      '8e30dff3ac4c8434c49a7036fa15564bdbb6044e42bf04550bf1a096ad7e6a52',
    ),
    projector: _file(
      'gemma-4-E2B-it-GGUF',
      '2a8538c2e2d4687953a86c422c7c623cfd022880',
      'mmproj-gemma-4-E2B-it-Q8_0.gguf',
      557368096,
      '042cc2561806cd3b5cb5efb25cab76911e3100c43cc09d854904f921924b1429',
    ),
  ),
  LocalModel(
    id: 'gemma-4-e4b',
    tier: LocalModelTier.balanced,
    name: 'Gemma 4 E4B',
    blurb: 'Better answers. Suits iPads and Macs with 8 to 15 GB of memory.',
    minRamGb: 8,
    weights: _file(
      'gemma-4-E4B-it-GGUF',
      '8903cb408c7df39cde2ed15fac397e6d7be92951',
      'gemma-4-E4B-it-Q4_0.gguf',
      4590807392,
      'a555b900214b477d8880e7832e0b8925e139b0159640036b09fe472b6f2097f2',
    ),
    projector: _file(
      'gemma-4-E4B-it-GGUF',
      '8903cb408c7df39cde2ed15fac397e6d7be92951',
      'mmproj-gemma-4-E4B-it-Q8_0.gguf',
      559874848,
      '9257f21a0f5358204b4a612cff83fad2e56412f4f607f0049331ce60c0cf9d34',
    ),
  ),
  LocalModel(
    id: 'gemma-4-12b',
    tier: LocalModelTier.pro,
    name: 'Gemma 4 12B',
    blurb: 'Best quality. Needs a computer with 16 GB of memory or more.',
    minRamGb: 16,
    weights: _file(
      'gemma-4-12B-it-GGUF',
      '501d13dba70e3c02b1b12c78fd9e6b08ad413960',
      'gemma-4-12B-it-Q4_0.gguf',
      7219673216,
      '3712b9bd32cae83a22f67ee7a4466d8d7a4f21646ac8a07d19bf9418e8767a70',
    ),
    projector: _file(
      'gemma-4-12B-it-GGUF',
      '501d13dba70e3c02b1b12c78fd9e6b08ad413960',
      'mmproj-gemma-4-12B-it-Q8_0.gguf',
      158987648,
      '6b1088334bda27d7f293dcf426c0efaf1f1f20b65415ea354b695dbed9a0d65d',
    ),
  ),
];

LocalModel? localModelById(String id) =>
    kLocalModels.where((m) => m.id == id).firstOrNull;

const _gb = 1024 * 1024 * 1024;

/// What this device can run: physical memory and free space. Null means the
/// platform would not say, which never blocks a download.
class DeviceCapability {
  const DeviceCapability({
    this.ramBytes,
    this.freeDiskBytes,
    this.isTablet = false,
  });
  final int? ramBytes;
  final int? freeDiskBytes;

  /// iPad or an Android tablet: capped at Balanced, whatever the memory,
  /// because the system ends apps that hold too much.
  final bool isTablet;

  double? get ramGb => ramBytes == null ? null : ramBytes! / _gb;

  bool hasRoomFor(LocalModel m) =>
      freeDiskBytes == null || freeDiskBytes! >= m.requiredFreeBytes;

  /// The tier by memory alone (smaller when memory is unknown).
  LocalModel get byMemory {
    final gb = ramGb;
    var tier = LocalModelTier.compact;
    if (gb != null) {
      if (gb >= 16) {
        tier = LocalModelTier.pro;
      } else if (gb >= 8) {
        tier = LocalModelTier.balanced;
      }
    }
    if (isTablet && tier == LocalModelTier.pro) tier = LocalModelTier.balanced;
    return kLocalModels.firstWhere((m) => m.tier == tier);
  }

  /// The best model that fits in memory and in free space: the memory tier,
  /// stepping down while the disk is too full. Compact when nothing fits, so
  /// the setup card can say how much space is needed.
  LocalModel recommendedModelForDevice() {
    final start = kLocalModels.indexOf(byMemory);
    for (var i = start; i >= 0; i--) {
      if (hasRoomFor(kLocalModels[i])) return kLocalModels[i];
    }
    return kLocalModels.first;
  }

  /// Tiers the person may pick under "Advanced", and why not when blocked.
  String? whyNotAdvisable(LocalModel m) {
    if (!hasRoomFor(m)) {
      final need = (m.requiredFreeBytes / _gb).toStringAsFixed(1);
      return 'Needs $need GB free';
    }
    final gb = ramGb;
    if (gb != null && gb < m.minRamGb) {
      return 'Wants ${m.minRamGb} GB of memory';
    }
    return null;
  }

  @override
  String toString() =>
      'DeviceCapability(ram: ${ramGb?.toStringAsFixed(1)} GB, '
      'free: ${freeDiskBytes == null ? '?' : (freeDiskBytes! / _gb).toStringAsFixed(1)} GB, '
      'tablet: $isTablet)';
}

/// Human size, for example "3.4 GB".
String formatBytes(int bytes) {
  if (bytes >= _gb) return '${(bytes / _gb).toStringAsFixed(1)} GB';
  final mb = bytes / (1024 * 1024);
  return '${math.max(1, mb.round())} MB';
}
