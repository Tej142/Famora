/// Application-wide constants and layout breakpoints.
class AppConstants {
  AppConstants._();

  /// Base URL for the Flask REST API, injected via:
  /// `--dart-define=API_BASE_URL=https://...`
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:5000',
  );

  static const String apiPrefix = '/api/v1';

  // Layout & geometry (8px grid)
  static const double maxContentWidth = 1120;
  static const double wideBreakpoint = 900;
  static const double cardRadius = 16;
  static const double controlRadius = 10;
  static const double buttonHeight = 44;
  static const double minTapTarget = 44;

  // Domain rules
  static const int maxDescriptionLength = 100;

  static const List<String> familyRoles = [
    'Father',
    'Mother',
    'Brother',
    'Sister',
    'Son',
    'Daughter',
    'Grandfather',
    'Grandmother',
    'Uncle',
    'Aunt',
    'Cousin',
    'Other',
  ];
}
