/// Package version, sent in the X-VersionGate-SDK header. Keep equal to pubspec.yaml.
const String vgSdkVersion = '0.1.0';

/// Placeholder host until the domain decision (replaced in TASK-073).
const String vgDefaultBaseUrl = 'https://check.versiongate.invalid';

/// Response bodies larger than this are invalid (contract kit rule).
const int vgMaxBodyBytes = 65536;
