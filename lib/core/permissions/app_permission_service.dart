import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:geolocator/geolocator.dart';

/// Owns the first-run location request and the settings-only recovery path.
///
/// Precise location is never uploaded by this service. The developer search
/// screen separately asks the user to opt into nearby discovery before it
/// sends a location to the private, expiring discovery RPC.
abstract final class AppPermissionService {
  static const _storage = FlutterSecureStorage();
  static const _locationPromptedKey = 'hellodev.location.prompted.v1';
  static Future<void>? _initialLocationRequest;

  static Future<void> requestInitialLocationPermission() {
    return _initialLocationRequest ??= _requestInitialLocationPermission();
  }

  static Future<void> _requestInitialLocationPermission() async {
    if (kIsWeb) return;

    try {
      final alreadyAsked = await _storage.read(key: _locationPromptedKey);
      if (alreadyAsked == 'true') return;

      final current = await Geolocator.checkPermission();
      if (current == LocationPermission.always ||
          current == LocationPermission.whileInUse) {
        await _storage.write(key: _locationPromptedKey, value: 'true');
        return;
      }

      // Persist before displaying the OS dialog so a denial is never followed
      // by another unsolicited prompt on the next app launch.
      await _storage.write(key: _locationPromptedKey, value: 'true');
      if (current == LocationPermission.deniedForever) return;
      await Geolocator.requestPermission();
    } catch (error) {
      debugPrint('HelloDev location permission request failed: $error');
    }
  }

  static Future<bool> hasLocationPermission() async {
    if (kIsWeb) return false;
    try {
      final permission = await Geolocator.checkPermission();
      return permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> locationServicesEnabled() async {
    if (kIsWeb) return false;
    try {
      return Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openAppSettings() async {
    if (kIsWeb) return false;
    try {
      return Geolocator.openAppSettings();
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openLocationSettings() async {
    if (kIsWeb) return false;
    try {
      return Geolocator.openLocationSettings();
    } catch (_) {
      return false;
    }
  }

  static Future<void> showLocationSettingsHelp(
    BuildContext context, {
    bool servicesDisabled = false,
  }) async {
    if (!context.mounted) return;
    final openSettings = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          servicesDisabled ? 'Turn on device location' : 'Allow location for HelloDev',
        ),
        content: Text(
          servicesDisabled
              ? 'Location services are turned off. Turn on Location in your phone settings, then return to HelloDev.'
              : 'Location permission was not granted. To use nearby developer discovery, open Settings → Apps → HelloDev → Permissions → Location and allow location access. HelloDev will not ask again automatically.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Open settings'),
          ),
        ],
      ),
    );
    if (openSettings == true) {
      if (servicesDisabled) {
        await openLocationSettings();
      } else {
        await openAppSettings();
      }
    }
  }
}
