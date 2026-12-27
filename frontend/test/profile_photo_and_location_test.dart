import 'dart:typed_data';

import 'package:aplikasi_economy_digital_ai/core/utils/location_helper.dart';
import 'package:aplikasi_economy_digital_ai/core/utils/profile_photo_validator.dart';
import 'package:aplikasi_economy_digital_ai/presentation/shared/user_profile_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

// Minimal valid 1x1 PNG
final _validPng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
  0x89, 0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41,
  0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00,
  0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE,
  0x42, 0x60, 0x82,
]);

final _validJpegHeader = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);

final _validWebpHeader = Uint8List.fromList([
  0x52, 0x49, 0x46, 0x46, 0x10, 0x00, 0x00, 0x00,
  0x57, 0x45, 0x42, 0x50,
]);

void main() {
  group('validateProfilePhoto', () {
    test('accepts valid JPG, PNG, and WEBP files within 2 MB', () {
      final png = validateProfilePhoto(bytes: _validPng, fileName: 'avatar.png');
      expect(png.contentType, 'image/png');
      expect(png.extension, 'png');

      final jpg = validateProfilePhoto(
        bytes: _validJpegHeader,
        fileName: 'photo.JPEG',
      );
      expect(jpg.contentType, 'image/jpeg');
      expect(jpg.extension, 'jpg');

      final webp = validateProfilePhoto(
        bytes: _validWebpHeader,
        fileName: 'avatar.webp',
      );
      expect(webp.contentType, 'image/webp');
      expect(webp.extension, 'webp');
    });

    test('rejects empty files and files exceeding 2 MB', () {
      expect(
        () => validateProfilePhoto(bytes: Uint8List(0), fileName: 'a.jpg'),
        throwsA(isA<ProfilePhotoValidationException>()),
      );

      final oversized = Uint8List(kMaxProfilePhotoBytes + 1)
        ..[0] = 0xFF
        ..[1] = 0xD8
        ..[2] = 0xFF;
      expect(
        () => validateProfilePhoto(bytes: oversized, fileName: 'big.jpg'),
        throwsA(isA<ProfilePhotoValidationException>()),
      );
    });

    test('rejects disallowed extensions and spoofed file content', () {
      expect(
        () => validateProfilePhoto(bytes: _validPng, fileName: 'evil.svg'),
        throwsA(isA<ProfilePhotoValidationException>()),
      );
      expect(
        () => validateProfilePhoto(
          bytes: Uint8List.fromList([0x25, 0x50, 0x44, 0x46]), // %PDF
          fileName: 'fake.jpg',
        ),
        throwsA(isA<ProfilePhotoValidationException>()),
      );
    });
  });

  group('UserProfileView photo preview and default location', () {
    testWidgets('shows preview before save and persists avatar + location on save', (
      tester,
    ) async {
      var uploadCalls = 0;
      Map<String, dynamic>? savedProfile;
      Map<String, dynamic>? savedMetadata;

      final fakePhoto = validateProfilePhoto(
        bytes: _validPng,
        fileName: 'new_avatar.png',
      );
      final fakeHelper = LocationHelper(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.whileInUse,
        getCurrentPosition: () async => Position(
          longitude: 106.1169,
          latitude: -2.1316,
          timestamp: DateTime.utc(2026, 12, 27, 9, 0),
          accuracy: 5,
          altitude: 0,
          altitudeAccuracy: 0,
          heading: 0,
          headingAccuracy: 0,
          speed: 0,
          speedAccuracy: 0,
        ),
        reverseGeocode: (_, _) async => const GeocodedAddress(
          fullAddress: 'Jl. Merdeka No. 10, Pangkalpinang',
          shortLocation: 'Pangkalpinang',
        ),
        clock: () => DateTime.utc(2026, 12, 27, 9, 0),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UserProfileView(
              userId: 'user-1',
              roleLabel: 'Pembeli',
              displayName: 'Budi Santoso',
              email: 'budi@example.com',
              accountStatus: 'ACTIVE',
              showDefaultAddress: true,
              locationHelper: fakeHelper,
              onPickAvatar: () async => fakePhoto,
              onUploadAvatar: (_) async {
                uploadCalls++;
                return 'https://example.supabase.co/storage/v1/object/public/profile-avatars/user-1/avatar.png';
              },
              onSaveProfile: (profileUpdates, metadataUpdates) async {
                savedProfile = profileUpdates;
                savedMetadata = metadataUpdates;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Camera button is visible and picking shows preview before upload
      await tester.tap(find.byKey(const Key('profile_photo_camera_button')));
      await tester.pumpAndSettle();

      expect(
        find.text('Preview foto baru (belum disimpan)'),
        findsOneWidget,
      );
      expect(uploadCalls, 0);

      // Tap "Gunakan Lokasi Saat Ini"
      final locBtn = find.text('Gunakan Lokasi Saat Ini');
      await tester.ensureVisible(locBtn);
      await tester.tap(locBtn);
      await tester.pumpAndSettle();

      expect(find.textContaining('Koordinat: -2.131600, 106.116900'), findsOneWidget);

      // Now save changes
      final saveBtn = find.text('Simpan Perubahan');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(uploadCalls, 1);
      expect(
        savedProfile?['avatar_url'],
        'https://example.supabase.co/storage/v1/object/public/profile-avatars/user-1/avatar.png',
      );
      expect(
        savedProfile?['default_address'],
        'Jl. Merdeka No. 10, Pangkalpinang',
      );
      expect(savedProfile?['latitude'], -2.1316);
      expect(savedProfile?['longitude'], 106.1169);
      expect(savedProfile?['location_updated_at'], isNotNull);
      expect(savedMetadata?['avatar_url'], savedProfile?['avatar_url']);
      expect(savedMetadata?['latitude'], -2.1316);
    });
  });
}
