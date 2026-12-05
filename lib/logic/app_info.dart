/// Shown in Settings so testers can tell builds apart.
/// Keep in step with `version:` in pubspec.yaml (1.3.2+5 = build 3.2, code 5).
class AppInfo {
  static const buildName = '3.2';
  static const buildNumber = 5;
  static const label = 'Version $buildName (build $buildNumber)';
}
