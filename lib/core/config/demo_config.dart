/// Compile-time demo configuration used for browser preview deployments
/// (e.g. `--dart-define=USE_FIREBASE=false --dart-define=HR_DEMO=true`).
///
/// Defaults to `false` so standard mobile builds and automated test suites
/// behave identically to production.
class DemoConfig {
  static const bool isHrDemo = bool.fromEnvironment(
    'HR_DEMO',
    defaultValue: false,
  );
}
