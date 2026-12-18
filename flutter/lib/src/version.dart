/// Package version, sent in the X-VersionFloor-SDK header. Keep equal to pubspec.yaml.
const String vfSdkVersion = '0.1.1';

/// Production decision host.
const String vfDefaultBaseUrl = 'https://check.versionfloor.com';

/// Response bodies larger than this are invalid.
const int vfMaxBodyBytes = 65536;
