/// Package version, sent in the X-VersionFloor-SDK header. Keep equal to pubspec.yaml.
const String vfSdkVersion = '0.1.0';

/// Placeholder host until the domain decision (replaced in TASK-073).
const String vfDefaultBaseUrl = 'https://check.versionfloor.invalid';

/// Response bodies larger than this are invalid (06 section 4, D-93).
const int vfMaxBodyBytes = 65536;
