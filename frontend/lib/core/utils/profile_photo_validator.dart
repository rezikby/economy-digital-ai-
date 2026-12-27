import 'dart:typed_data';

class ProfilePhotoValidationException implements Exception {
  const ProfilePhotoValidationException(this.message);

  final String message;

  @override
  String toString() => message;
}

class ValidatedProfilePhoto {
  const ValidatedProfilePhoto({
    required this.bytes,
    required this.fileName,
    required this.extension,
    required this.contentType,
  });

  final Uint8List bytes;
  final String fileName;
  final String extension;
  final String contentType;
}

const int kMaxProfilePhotoBytes = 2 * 1024 * 1024; // 2 MB

const Set<String> kAllowedProfilePhotoExtensions = {
  'jpg',
  'jpeg',
  'png',
  'webp',
};

const Set<String> kAllowedProfilePhotoMimeTypes = {
  'image/jpeg',
  'image/png',
  'image/webp',
};

ValidatedProfilePhoto validateProfilePhoto({
  required Uint8List bytes,
  required String fileName,
  String? mimeType,
}) {
  if (bytes.isEmpty) {
    throw const ProfilePhotoValidationException(
      'File foto kosong. Pilih foto lain dari galeri.',
    );
  }

  if (bytes.length > kMaxProfilePhotoBytes) {
    throw const ProfilePhotoValidationException(
      'Ukuran foto maksimal 2 MB.',
    );
  }

  final lowerName = fileName.trim().toLowerCase();
  final rawExt = lowerName.contains('.') ? lowerName.split('.').last : '';
  final normalizedMime = (mimeType ?? '').trim().toLowerCase();

  String? resolvedExt;
  String? resolvedMime;

  if (rawExt == 'png' || normalizedMime == 'image/png') {
    resolvedExt = 'png';
    resolvedMime = 'image/png';
  } else if (rawExt == 'webp' || normalizedMime == 'image/webp') {
    resolvedExt = 'webp';
    resolvedMime = 'image/webp';
  } else if (rawExt == 'jpg' ||
      rawExt == 'jpeg' ||
      normalizedMime == 'image/jpeg') {
    resolvedExt = 'jpg';
    resolvedMime = 'image/jpeg';
  }

  if (resolvedExt == null ||
      resolvedMime == null ||
      !kAllowedProfilePhotoMimeTypes.contains(resolvedMime)) {
    throw const ProfilePhotoValidationException(
      'Format foto harus JPG, PNG, atau WEBP.',
    );
  }

  if (rawExt.isNotEmpty && !kAllowedProfilePhotoExtensions.contains(rawExt)) {
    throw const ProfilePhotoValidationException(
      'Format foto harus JPG, PNG, atau WEBP.',
    );
  }

  final signatureMatches = switch (resolvedMime) {
    'image/jpeg' => _isJpeg(bytes),
    'image/png' => _isPng(bytes),
    'image/webp' => _isWebp(bytes),
    _ => false,
  };
  if (!signatureMatches) {
    throw const ProfilePhotoValidationException(
      'Isi file tidak sesuai dengan format gambar JPG, PNG, atau WEBP.',
    );
  }

  return ValidatedProfilePhoto(
    bytes: bytes,
    fileName: fileName,
    extension: resolvedExt,
    contentType: resolvedMime,
  );
}

bool _isJpeg(Uint8List bytes) {
  return bytes.length >= 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF;
}

bool _isPng(Uint8List bytes) {
  return bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4E &&
      bytes[3] == 0x47 &&
      bytes[4] == 0x0D &&
      bytes[5] == 0x0A &&
      bytes[6] == 0x1A &&
      bytes[7] == 0x0A;
}

bool _isWebp(Uint8List bytes) {
  return bytes.length >= 12 &&
      bytes[0] == 0x52 && // R
      bytes[1] == 0x49 && // I
      bytes[2] == 0x46 && // F
      bytes[3] == 0x46 && // F
      bytes[8] == 0x57 && // W
      bytes[9] == 0x45 && // E
      bytes[10] == 0x42 && // B
      bytes[11] == 0x50; // P
}
