/// Shown in Settings so testers can tell builds apart.
/// Keep in step with `version:` in pubspec.yaml (1.3.3+6 = build 3.3, code 6).
class AppInfo {
  static const buildName = '3.3';
  static const buildNumber = 6;
  static const label = 'Version $buildName (build $buildNumber)';
}
