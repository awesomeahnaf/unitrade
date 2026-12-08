import 'dart:typed_data';
import 'package:image/image.dart' as img;

/// Listing photos are stored inside the Firestore document (base64), and a
/// document may not exceed 1 MiB. Phone photos are several MB, so every photo is
/// normalised here: validated, rotated upright, resized and re-encoded as JPEG.
class ImageService {
  static const maxBytes = 380 * 1024;

  /// Returns a JPEG of at most [maxBytes] (longest edge <= 900px).
  /// Throws [FormatException] if the bytes are not a readable image.
  /// Top-level-friendly so it can be handed to `compute`.
  static Uint8List prepare(Uint8List raw) {
    var im = img.decodeImage(raw);
    if (im == null) throw const FormatException('Unsupported image');
    im = img.bakeOrientation(im); // phone photos carry their rotation in EXIF

    var edge = 900, quality = 82;
    while (true) {
      final scaled = (im.width <= edge && im.height <= edge)
          ? im
          : (im.width >= im.height
              ? img.copyResize(im, width: edge)
              : img.copyResize(im, height: edge));
      final out = img.encodeJpg(scaled, quality: quality);
      if (out.length <= maxBytes || edge <= 240) return out;
      if (quality > 55) {
        quality -= 9;
      } else {
        edge = (edge * 0.8).round();
      }
    }
  }
}

/// Entry point for `compute()`.
Uint8List prepareListingPhoto(Uint8List raw) => ImageService.prepare(raw);
