/** Package version, sent in the X-VersionFloor-SDK header. Keep equal to package.json. */
export const SDK_VERSION = '0.1.0';

/** Placeholder host until the domain decision (replaced in TASK-073). */
export const DEFAULT_BASE_URL = 'https://check.versionfloor.invalid';

/** Response bodies larger than this are invalid (contract kit rule). */
export const MAX_BODY_BYTES = 65536;
