// `version` from package.json in the Vue app. Flutter passes the pubspec
// version to every build as FLUTTER_BUILD_NAME / FLUTTER_BUILD_NUMBER.
const String appVersion = String.fromEnvironment('FLUTTER_BUILD_NAME', defaultValue: '1.22.1');
const String appBuildNumber = String.fromEnvironment('FLUTTER_BUILD_NUMBER', defaultValue: '59');
