import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geocoding/geocoding.dart' as geocoding;
import 'package:geolocator/geolocator.dart';

enum LocationErrorType {
  serviceDisabled,
  permissionDenied,
  permissionDeniedForever,
  invalidCoordinates,
  timeout,
  failed,
}

class LocationHelperException implements Exception {
  const LocationHelperException(this.type, this.message);

  final LocationErrorType type;
  final String message;

  bool get canOpenLocationSettings => type == LocationErrorType.serviceDisabled;

  bool get canOpenAppSettings =>
      type == LocationErrorType.permissionDeniedForever;

  @override
  String toString() => message;
}

class LocationResult {
  const LocationResult({
    required this.latitude,
    required this.longitude,
    required this.address,
    required this.shortLocation,
    required this.updatedAt,
  });

  final double latitude;
  final double longitude;
  final String address;
  final String shortLocation;
  final DateTime updatedAt;

  String get formattedCoordinates =>
      '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';

  Map<String, dynamic> toProfileFields() => {
    'default_address': address.trim(),
    'latitude': latitude,
    'longitude': longitude,
    'location_updated_at': updatedAt.toUtc().toIso8601String(),
  };

  Map<String, dynamic> toMetadataFields() => {
    'default_address': address.trim(),
    'latitude': latitude,
    'longitude': longitude,
    'location_updated_at': updatedAt.toUtc().toIso8601String(),
  };
}

class GeocodedAddress {
  const GeocodedAddress({
    required this.fullAddress,
    required this.shortLocation,
  });

  final String fullAddress;
  final String shortLocation;
}

typedef LocationServiceCheck = Future<bool> Function();
typedef LocationPermissionCheck = Future<LocationPermission> Function();
typedef LocationPermissionRequest = Future<LocationPermission> Function();
typedef PositionFetcher = Future<Position> Function();
typedef ReverseGeocoder =
    Future<GeocodedAddress> Function(double latitude, double longitude);
typedef SettingsOpener = Future<bool> Function();

bool isValidCoordinates(double? latitude, double? longitude) {
  if (latitude == null || longitude == null) return false;
  if (!latitude.isFinite || !longitude.isFinite) return false;
  return latitude >= -90 &&
      latitude <= 90 &&
      longitude >= -180 &&
      longitude <= 180;
}

class LocationHelper {
  LocationHelper({
    LocationServiceCheck? isLocationServiceEnabled,
    LocationPermissionCheck? checkPermission,
    LocationPermissionRequest? requestPermission,
    PositionFetcher? getCurrentPosition,
    ReverseGeocoder? reverseGeocode,
    SettingsOpener? openLocationSettings,
    SettingsOpener? openAppSettings,
    DateTime Function()? clock,
  }) : _isLocationServiceEnabled =
           isLocationServiceEnabled ?? Geolocator.isLocationServiceEnabled,
       _checkPermission = checkPermission ?? Geolocator.checkPermission,
       _requestPermission = requestPermission ?? Geolocator.requestPermission,
       _getCurrentPosition = getCurrentPosition ?? _defaultGetCurrentPosition,
       _reverseGeocode = reverseGeocode ?? _defaultReverseGeocode,
       _openLocationSettings =
           openLocationSettings ?? Geolocator.openLocationSettings,
       _openAppSettings = openAppSettings ?? Geolocator.openAppSettings,
       _clock = clock ?? DateTime.now;

  final LocationServiceCheck _isLocationServiceEnabled;
  final LocationPermissionCheck _checkPermission;
  final LocationPermissionRequest _requestPermission;
  final PositionFetcher _getCurrentPosition;
  final ReverseGeocoder _reverseGeocode;
  final SettingsOpener _openLocationSettings;
  final SettingsOpener _openAppSettings;
  final DateTime Function() _clock;

  static Future<Position> _defaultGetCurrentPosition() {
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 15),
      ),
    );
  }

  static Future<GeocodedAddress> _defaultReverseGeocode(
    double latitude,
    double longitude,
  ) async {
    final fallback =
        '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
    if (kIsWeb) {
      return GeocodedAddress(fullAddress: fallback, shortLocation: fallback);
    }
    try {
      final placemarks = await geocoding.Geocoding()
          .placemarkFromCoordinates(latitude, longitude)
          .timeout(const Duration(seconds: 8));
      if (placemarks.isEmpty) {
        return GeocodedAddress(fullAddress: fallback, shortLocation: fallback);
      }
      final place = placemarks.first;
      final fullParts = <String>[
        if ((place.street ?? '').trim().isNotEmpty) place.street!.trim(),
        if ((place.subLocality ?? '').trim().isNotEmpty)
          place.subLocality!.trim(),
        if ((place.locality ?? '').trim().isNotEmpty) place.locality!.trim(),
        if ((place.subAdministrativeArea ?? '').trim().isNotEmpty)
          place.subAdministrativeArea!.trim(),
        if ((place.administrativeArea ?? '').trim().isNotEmpty)
          place.administrativeArea!.trim(),
        if ((place.postalCode ?? '').trim().isNotEmpty)
          place.postalCode!.trim(),
        if ((place.country ?? '').trim().isNotEmpty) place.country!.trim(),
      ];
      final shortParts = <String>[
        if ((place.locality ?? '').trim().isNotEmpty) place.locality!.trim(),
        if ((place.subAdministrativeArea ?? '').trim().isNotEmpty)
          place.subAdministrativeArea!.trim(),
        if ((place.administrativeArea ?? '').trim().isNotEmpty)
          place.administrativeArea!.trim(),
      ];

      final uniqueFull = <String>[];
      for (final part in fullParts) {
        if (!uniqueFull.any((e) => e.toLowerCase() == part.toLowerCase())) {
          uniqueFull.add(part);
        }
      }
      final uniqueShort = <String>[];
      for (final part in shortParts) {
        if (!uniqueShort.any((e) => e.toLowerCase() == part.toLowerCase())) {
          uniqueShort.add(part);
        }
      }

      final fullAddress = uniqueFull.isNotEmpty
          ? uniqueFull.join(', ')
          : fallback;
      final shortLocation = uniqueShort.isNotEmpty
          ? uniqueShort.join(', ')
          : fullAddress;
      return GeocodedAddress(
        fullAddress: fullAddress,
        shortLocation: shortLocation,
      );
    } catch (_) {
      return GeocodedAddress(fullAddress: fallback, shortLocation: fallback);
    }
  }

  Future<bool> openLocationSettings() => _openLocationSettings();

  Future<bool> openAppSettings() => _openAppSettings();

  /// Dipanggil hanya saat pengguna secara eksplisit menekan tombol
  /// "Gunakan Lokasi Saat Ini".
  Future<LocationResult> getCurrentLocation() async {
    bool serviceEnabled;
    try {
      serviceEnabled = await _isLocationServiceEnabled();
    } catch (_) {
      throw const LocationHelperException(
        LocationErrorType.failed,
        'Gagal memeriksa status GPS perangkat.',
      );
    }
    if (!serviceEnabled) {
      throw const LocationHelperException(
        LocationErrorType.serviceDisabled,
        'Layanan lokasi/GPS sedang mati. Aktifkan GPS lalu coba lagi.',
      );
    }

    LocationPermission permission;
    try {
      permission = await _checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await _requestPermission();
      }
    } catch (_) {
      throw const LocationHelperException(
        LocationErrorType.failed,
        'Gagal meminta izin lokasi perangkat.',
      );
    }

    if (permission == LocationPermission.deniedForever) {
      throw const LocationHelperException(
        LocationErrorType.permissionDeniedForever,
        'Izin lokasi diblokir. Buka Pengaturan aplikasi untuk mengizinkan akses lokasi.',
      );
    }
    if (permission == LocationPermission.denied) {
      throw const LocationHelperException(
        LocationErrorType.permissionDenied,
        'Izin lokasi ditolak. Berikan izin lokasi untuk mengisi alamat otomatis.',
      );
    }
    if (permission == LocationPermission.unableToDetermine) {
      throw const LocationHelperException(
        LocationErrorType.failed,
        'Status izin lokasi tidak dapat ditentukan.',
      );
    }

    late final Position position;
    try {
      position = await _getCurrentPosition();
    } on TimeoutException {
      throw const LocationHelperException(
        LocationErrorType.timeout,
        'Pengambilan lokasi melewati batas waktu. Pastikan sinyal GPS aktif.',
      );
    } on LocationServiceDisabledException {
      throw const LocationHelperException(
        LocationErrorType.serviceDisabled,
        'Layanan lokasi/GPS sedang mati. Aktifkan GPS lalu coba lagi.',
      );
    } on PermissionDeniedException {
      throw const LocationHelperException(
        LocationErrorType.permissionDenied,
        'Izin lokasi ditolak. Berikan izin lokasi untuk melanjutkan.',
      );
    } catch (_) {
      throw const LocationHelperException(
        LocationErrorType.failed,
        'Gagal mendapatkan koordinat lokasi saat ini.',
      );
    }

    if (!isValidCoordinates(position.latitude, position.longitude)) {
      throw const LocationHelperException(
        LocationErrorType.invalidCoordinates,
        'Koordinat lokasi tidak valid.',
      );
    }

    final geocoded = await _reverseGeocode(
      position.latitude,
      position.longitude,
    );

    return LocationResult(
      latitude: position.latitude,
      longitude: position.longitude,
      address: geocoded.fullAddress,
      shortLocation: geocoded.shortLocation,
      updatedAt: _clock().toUtc(),
    );
  }
}
