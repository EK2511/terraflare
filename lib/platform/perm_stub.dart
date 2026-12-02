/// Result of a platform permission request: granted, denied, unsupported.
Future<String> requestLocationPermission() async => 'unsupported';
Future<String> requestNotificationPermission() async => 'unsupported';

Future<List<double>?> currentPosition() async => null;
