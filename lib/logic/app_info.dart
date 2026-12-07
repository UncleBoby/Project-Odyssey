/// Shown in Settings so testers can tell builds apart.
/// Keep in step with `version:` in pubspec.yaml (1.3.4+7 = build 3.4, code 7).
class AppInfo {
  static const buildName = '3.4';
  static const buildNumber = 7;
  static const label = 'Version $buildName (build $buildNumber)';
}
