/// Force update, soft update and maintenance mode for Flutter apps.
library;

export 'src/interfaces.dart'
    show
        VgClock,
        VgDependencies,
        VgEnvironment,
        VgRequest,
        VgStorage,
        VgTransport,
        VgTransportNetworkError,
        VgTransportResponse,
        VgTransportResult,
        VgTransportTimeout,
        VgUrlOpener;
export 'src/models.dart'
    show
        VgDecision,
        VgErrorHandler,
        VgException,
        VgLogLevel,
        VgMaintenance,
        VgMaintenanceLink,
        VgOptions,
        VgSource,
        VgStatus,
        VgUpdate;
export 'src/version_gate.dart' show VersionGate;
