import 'dart:async';

import 'package:aplikasi_economy_digital_ai/core/utils/location_helper.dart';
import 'package:aplikasi_economy_digital_ai/presentation/shared/use_current_location_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

Position _fakePosition(double lat, double lng) {
  return Position(
    longitude: lng,
    latitude: lat,
    timestamp: DateTime.utc(2026, 12, 27, 8, 0),
    accuracy: 5,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0,
  );
}

void main() {
  group('isValidCoordinates', () {
    test('accepts valid boundary and normal coordinates', () {
      expect(isValidCoordinates(-2.1316, 106.1169), isTrue);
      expect(isValidCoordinates(-90, -180), isTrue);
      expect(isValidCoordinates(90, 180), isTrue);
      expect(isValidCoordinates(0, 0), isTrue);
    });

    test('rejects invalid, null, or non-finite coordinates', () {
      expect(isValidCoordinates(null, 106), isFalse);
      expect(isValidCoordinates(-2, null), isFalse);
      expect(isValidCoordinates(-91, 106), isFalse);
      expect(isValidCoordinates(91, 106), isFalse);
      expect(isValidCoordinates(0, -181), isFalse);
      expect(isValidCoordinates(0, 181), isFalse);
      expect(isValidCoordinates(double.nan, 106), isFalse);
      expect(isValidCoordinates(double.infinity, 106), isFalse);
    });
  });

  group('LocationHelper', () {
    test('throws serviceDisabled when GPS is off', () async {
      var requested = false;
      final helper = LocationHelper(
        isLocationServiceEnabled: () async => false,
        requestPermission: () async {
          requested = true;
          return LocationPermission.whileInUse;
        },
      );

      await expectLater(
        helper.getCurrentLocation(),
        throwsA(
          isA<LocationHelperException>()
              .having((e) => e.type, 'type', LocationErrorType.serviceDisabled)
              .having((e) => e.canOpenLocationSettings, 'canOpenGPS', isTrue),
        ),
      );
      expect(requested, isFalse);
    });

    test('throws permissionDenied when runtime permission is rejected', () async {
      final helper = LocationHelper(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.denied,
        requestPermission: () async => LocationPermission.denied,
      );

      await expectLater(
        helper.getCurrentLocation(),
        throwsA(
          isA<LocationHelperException>().having(
            (e) => e.type,
            'type',
            LocationErrorType.permissionDenied,
          ),
        ),
      );
    });

    test('throws permissionDeniedForever when blocked permanently', () async {
      final helper = LocationHelper(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.deniedForever,
      );

      await expectLater(
        helper.getCurrentLocation(),
        throwsA(
          isA<LocationHelperException>()
              .having(
                (e) => e.type,
                'type',
                LocationErrorType.permissionDeniedForever,
              )
              .having((e) => e.canOpenAppSettings, 'canOpenSettings', isTrue),
        ),
      );
    });

    test('returns geocoded LocationResult when permission is granted', () async {
      final fixedTime = DateTime.utc(2026, 12, 27, 8, 30);
      final helper = LocationHelper(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.denied,
        requestPermission: () async => LocationPermission.whileInUse,
        getCurrentPosition: () async => _fakePosition(-2.1316, 106.1169),
        reverseGeocode: (lat, lng) async => const GeocodedAddress(
          fullAddress: 'Jl. Jenderal Sudirman, Pangkalpinang',
          shortLocation: 'Pangkalpinang',
        ),
        clock: () => fixedTime,
      );

      final result = await helper.getCurrentLocation();
      expect(result.latitude, -2.1316);
      expect(result.longitude, 106.1169);
      expect(result.address, 'Jl. Jenderal Sudirman, Pangkalpinang');
      expect(result.shortLocation, 'Pangkalpinang');
      expect(result.updatedAt, fixedTime);
    });

    test('throws invalidCoordinates for out-of-bounds GPS output', () async {
      final helper = LocationHelper(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.always,
        getCurrentPosition: () async => _fakePosition(99, 200),
      );

      await expectLater(
        helper.getCurrentLocation(),
        throwsA(
          isA<LocationHelperException>().having(
            (e) => e.type,
            'type',
            LocationErrorType.invalidCoordinates,
          ),
        ),
      );
    });

    test('throws timeout when GPS lookup times out', () async {
      final helper = LocationHelper(
        isLocationServiceEnabled: () async => true,
        checkPermission: () async => LocationPermission.whileInUse,
        getCurrentPosition: () async => throw TimeoutException('timeout'),
      );

      await expectLater(
        helper.getCurrentLocation(),
        throwsA(
          isA<LocationHelperException>().having(
            (e) => e.type,
            'type',
            LocationErrorType.timeout,
          ),
        ),
      );
    });
  });

  group('UseCurrentLocationButton', () {
    testWidgets('only fetches location on tap', (tester) async {
      var calls = 0;
      LocationResult? picked;
      final helper = LocationHelper(
        isLocationServiceEnabled: () async {
          calls++;
          return true;
        },
        checkPermission: () async => LocationPermission.whileInUse,
        getCurrentPosition: () async => _fakePosition(-2.1316, 106.1169),
        reverseGeocode: (_, _) async => const GeocodedAddress(
          fullAddress: 'Pangkalpinang, Babel',
          shortLocation: 'Pangkalpinang',
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UseCurrentLocationButton(
              helper: helper,
              onLocationPicked: (loc) => picked = loc,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Must never access location automatically before user taps the button
      expect(calls, 0);
      expect(picked, isNull);

      await tester.tap(find.text('Gunakan Lokasi Saat Ini'));
      await tester.pumpAndSettle();

      expect(calls, 1);
      expect(picked?.address, 'Pangkalpinang, Babel');
    });

    testWidgets('shows Buka GPS action when service is disabled', (tester) async {
      var openedSettings = false;
      final helper = LocationHelper(
        isLocationServiceEnabled: () async => false,
        openLocationSettings: () async {
          openedSettings = true;
          return true;
        },
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UseCurrentLocationButton(
              helper: helper,
              onLocationPicked: (_) {},
            ),
          ),
        ),
      );

      await tester.tap(find.text('Gunakan Lokasi Saat Ini'));
      await tester.pumpAndSettle();

      expect(find.text('Buka GPS'), findsOneWidget);
      await tester.tap(find.text('Buka GPS'));
      await tester.pumpAndSettle();
      expect(openedSettings, isTrue);
    });
  });
}
