package dev.versionfloor

/** Marks members that exist for `versionfloor-compose` and may change in any release. */
@RequiresOptIn(message = "Internal to VersionFloor; not a stable API.")
@Retention(AnnotationRetention.BINARY)
public annotation class VersionFloorInternalApi
