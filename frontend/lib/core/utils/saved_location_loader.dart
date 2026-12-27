import 'package:supabase_flutter/supabase_flutter.dart';

class SavedProfileLocation {
  const SavedProfileLocation({
    this.address = '',
    this.phone = '',
    this.latitude,
    this.longitude,
    this.updatedAt,
  });

  final String address;
  final String phone;
  final double? latitude;
  final double? longitude;
  final DateTime? updatedAt;

  bool get hasCoordinates => latitude != null && longitude != null;
}

double? parseNullableDouble(Object? raw) {
  if (raw == null) return null;
  if (raw is num) {
    final value = raw.toDouble();
    return value.isFinite ? value : null;
  }
  if (raw is String) {
    final value = double.tryParse(raw.trim());
    return (value != null && value.isFinite) ? value : null;
  }
  return null;
}

DateTime? parseNullableDateTime(Object? raw) {
  if (raw is DateTime) return raw;
  if (raw is String && raw.trim().isNotEmpty) {
    return DateTime.tryParse(raw.trim())?.toLocal();
  }
  return null;
}

String formatLocationTimestamp(DateTime dt) {
  final local = dt.toLocal();
  final d = local.day.toString().padLeft(2, '0');
  final m = local.month.toString().padLeft(2, '0');
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  return '$d/$m/${local.year} $hh:$mm';
}

SavedProfileLocation savedLocationFromMaps({
  Map<String, dynamic>? profile,
  Map<String, dynamic>? metadata,
}) {
  final p = profile ?? const <String, dynamic>{};
  final m = metadata ?? const <String, dynamic>{};

  final profileAddr = (p['default_address'] ?? '').toString().trim();
  final metaAddr = (m['default_address'] ?? '').toString().trim();
  final profilePhone = (p['phone'] ?? '').toString().trim();
  final metaPhone = (m['phone'] ?? '').toString().trim();

  final lat =
      parseNullableDouble(p['latitude']) ?? parseNullableDouble(m['latitude']);
  final lng =
      parseNullableDouble(p['longitude']) ??
      parseNullableDouble(m['longitude']);
  final updatedAt =
      parseNullableDateTime(p['location_updated_at']) ??
      parseNullableDateTime(m['location_updated_at']);

  return SavedProfileLocation(
    address: profileAddr.isNotEmpty ? profileAddr : metaAddr,
    phone: profilePhone.isNotEmpty ? profilePhone : metaPhone,
    latitude: lat,
    longitude: lng,
    updatedAt: updatedAt,
  );
}

Future<SavedProfileLocation> loadSavedProfileLocation() async {
  try {
    final client = Supabase.instance.client;
    final user = client.auth.currentUser;
    if (user == null) return const SavedProfileLocation();
    final meta = user.userMetadata ?? const <String, dynamic>{};

    Map<String, dynamic>? profile;
    try {
      profile = await client
          .from('profiles')
          .select('phone, default_address, latitude, longitude, location_updated_at')
          .eq('id', user.id)
          .maybeSingle();
    } catch (_) {
      try {
        profile = await client
            .from('profiles')
            .select('phone')
            .eq('id', user.id)
            .maybeSingle();
      } catch (_) {}
    }

    return savedLocationFromMaps(profile: profile, metadata: meta);
  } catch (_) {
    return const SavedProfileLocation();
  }
}
