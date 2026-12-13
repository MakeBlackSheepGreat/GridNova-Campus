/// Prevent integration tests from opening or mutating the user's debug vault.
///
/// Run Flutter integration tests with both the Gradle environment variable
/// `GRIDNOVA_DEVICE_ACCEPTANCE=true` and this Dart define. The Gradle variable
/// gives the install a separate application ID and storage sandbox.
void requireDeviceAcceptanceBuild() {
  if (!const bool.fromEnvironment('GRIDNOVA_DEVICE_ACCEPTANCE')) {
    throw StateError(
      'Use an isolated package ID for device tests. Set '
      'GRIDNOVA_DEVICE_ACCEPTANCE=true and pass '
      '--dart-define=GRIDNOVA_DEVICE_ACCEPTANCE=true.',
    );
  }
}
