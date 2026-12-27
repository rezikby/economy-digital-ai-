import 'package:flutter/material.dart';

import '../../core/utils/location_helper.dart';

class UseCurrentLocationButton extends StatefulWidget {
  const UseCurrentLocationButton({
    super.key,
    required this.onLocationPicked,
    this.onError,
    this.helper,
    this.label = 'Gunakan Lokasi Saat Ini',
    this.compact = false,
  });

  final ValueChanged<LocationResult> onLocationPicked;
  final ValueChanged<LocationHelperException>? onError;
  final LocationHelper? helper;
  final String label;
  final bool compact;

  @override
  State<UseCurrentLocationButton> createState() =>
      _UseCurrentLocationButtonState();
}

class _UseCurrentLocationButtonState extends State<UseCurrentLocationButton> {
  bool _isLoading = false;

  LocationHelper get _helper => widget.helper ?? LocationHelper();

  Future<void> _fetchLocation() async {
    if (_isLoading) return;
    setState(() => _isLoading = true);
    try {
      final result = await _helper.getCurrentLocation();
      if (!mounted) return;
      widget.onLocationPicked(result);
    } on LocationHelperException catch (error) {
      if (!mounted) return;
      if (widget.onError != null) {
        widget.onError!(error);
      } else {
        _showErrorSnackBar(error);
      }
    } catch (_) {
      if (!mounted) return;
      const fallback = LocationHelperException(
        LocationErrorType.failed,
        'Gagal mengambil lokasi saat ini.',
      );
      if (widget.onError != null) {
        widget.onError!(fallback);
      } else {
        _showErrorSnackBar(fallback);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showErrorSnackBar(LocationHelperException error) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    SnackBarAction? action;
    if (error.canOpenLocationSettings) {
      action = SnackBarAction(
        label: 'Buka GPS',
        onPressed: () {
          _helper.openLocationSettings();
        },
      );
    } else if (error.canOpenAppSettings) {
      action = SnackBarAction(
        label: 'Pengaturan',
        onPressed: () {
          _helper.openAppSettings();
        },
      );
    }
    messenger.showSnackBar(
      SnackBar(
        content: Text(error.message),
        action: action,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.compact) {
      return TextButton.icon(
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          minimumSize: Size.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          foregroundColor: const Color(0xFF2563EB),
        ),
        onPressed: _isLoading ? null : _fetchLocation,
        icon: _isLoading
            ? const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.my_location_rounded, size: 16),
        label: Text(
          _isLoading ? 'Mengambil lokasi...' : widget.label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
        ),
      );
    }

    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: const Color(0xFF2563EB),
        side: const BorderSide(color: Color(0xFFBFDBFE)),
        backgroundColor: const Color(0xFFEFF6FF),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: _isLoading ? null : _fetchLocation,
      icon: _isLoading
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.my_location_rounded, size: 18),
      label: Text(
        _isLoading ? 'Mengambil lokasi...' : widget.label,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
  }
}
