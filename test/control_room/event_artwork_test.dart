import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:newitt_media_control_room/backend/event_artwork_repository.dart';

void main() {
  test('private artwork only accepts supported raster signatures', () {
    expect(
      eventArtworkMimeType(
        Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 0]),
      ),
      'image/png',
    );
    expect(
      eventArtworkMimeType(
        Uint8List.fromList([255, 216, 255, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
      ),
      'image/jpeg',
    );
    expect(
      eventArtworkMimeType(Uint8List.fromList(ascii.encode('RIFF0000WEBP'))),
      'image/webp',
    );
    expect(
      eventArtworkMimeType(
        Uint8List.fromList(ascii.encode('<svg></svg><script>')),
      ),
      isNull,
    );
    expect(eventArtworkMimeType(Uint8List(0)), isNull);
    expect(eventArtworkMimeType(Uint8List(maxEventArtworkBytes + 1)), isNull);
  });
}
