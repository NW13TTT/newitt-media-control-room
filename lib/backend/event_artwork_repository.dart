import 'dart:typed_data';

const maxEventArtworkBytes = 10 * 1024 * 1024;

String? eventArtworkMimeType(Uint8List bytes) {
  if (bytes.length < 12 || bytes.length > maxEventArtworkBytes) return null;
  bool matches(int offset, List<int> signature) {
    for (var i = 0; i < signature.length; i++) {
      if (bytes[offset + i] != signature[i]) return false;
    }
    return true;
  }

  if (matches(0, [255, 216, 255])) return 'image/jpeg';
  if (matches(0, [137, 80, 78, 71, 13, 10, 26, 10])) return 'image/png';
  if (matches(0, [82, 73, 70, 70]) && matches(8, [87, 69, 66, 80])) {
    return 'image/webp';
  }
  return null;
}

abstract interface class WebsiteEventArtworkRepository {
  Future<String> stageEventArtwork(String websiteId, Uint8List bytes);

  Future<String> previewEventArtwork(String websiteId, String path);
}
