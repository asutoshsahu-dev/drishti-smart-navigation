/// Centralized Application Versioning & Branding
///
/// Follows Semantic Versioning (`MAJOR.MINOR.PATCH+BUILD`) matching `pubspec.yaml`.
/// Bump with every release/update via `tool/bump_version.ps1`.
class AppVersion {
  /// Semantic Version (`MAJOR.MINOR.PATCH`)
  static const String version = '1.5.21';

  /// Monotonic Android/iOS Build Number (`+BUILD` in pubspec.yaml)
  static const int buildNumber = 39;

  /// Full SemVer + Build identifier (exact match to `pubspec.yaml`)
  static const String fullVersion = '$version+$buildNumber';

  /// User-facing professional version label (`v1.0.0 (1)`)
  static const String display = 'v$version ($buildNumber)';
}
