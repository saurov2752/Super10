// Where the backend lives. Override at build/run time:
//   flutter run --dart-define=CRIC_API=https://api.yourdomain.com
//
// Defaults to the Android emulator's host alias (10.0.2.2) hitting a local backend
// on port 8787. Use your machine's LAN IP for a physical device, or your deployed
// URL in production. Empty string disables live sync (app stays fully offline).
class BackendConfig {
  // Defaults to the live Render deployment, so `flutter run` connects to production
  // with no flags. For local backend dev, override:
  //   flutter run --dart-define=CRIC_API=http://10.0.2.2:8787   (Android emulator)
  static const String httpBase =
      String.fromEnvironment('CRIC_API', defaultValue: 'https://cricpulse-hqz0.onrender.com');

  static bool get enabled => httpBase.isNotEmpty;

  static String get wsBase {
    if (httpBase.startsWith('https')) return httpBase.replaceFirst('https', 'wss');
    return httpBase.replaceFirst('http', 'ws');
  }

  /// Shareable overlay URL (set OVERLAY_BASE to where you host overlay.html).
  static const String overlayBase =
      String.fromEnvironment('CRIC_OVERLAY', defaultValue: '');
  static const String scorecardBase =
      String.fromEnvironment('CRIC_SCORECARD', defaultValue: '');
}
