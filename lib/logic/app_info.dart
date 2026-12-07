/// Shown in Settings so testers can tell builds apart.
/// Keep in step with `version:` in pubspec.yaml (1.3.5+8 = build 3.5, code 8).
class AppInfo {
  static const buildName = '3.5';
  static const buildNumber = 8;
  static const label = 'Version $buildName (build $buildNumber)';
}
