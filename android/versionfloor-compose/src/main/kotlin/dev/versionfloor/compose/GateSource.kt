package dev.versionfloor.compose

import dev.versionfloor.Decision
import dev.versionfloor.VersionFloorInternalApi
import dev.versionfloor.ui.DefaultVersionFloorActions
import dev.versionfloor.ui.VersionFloorActions
import dev.versionfloor.ui.VersionFloorPresenter
import kotlinx.coroutines.flow.StateFlow
import dev.versionfloor.VersionFloor as Sdk

/** What the gate reads from the SDK; a fake in tests. */
internal interface GateSource {
    val decision: StateFlow<Decision>
    val firstResolved: StateFlow<Boolean>
    val holdUntilFirstDecision: Boolean
    val actions: VersionFloorActions

    fun cacheTtlSeconds(): Long?

    suspend fun check(force: Boolean)

    /** Runs [block] on every process start; main thread only. Returns the function that stops it. */
    fun onProcessStart(block: Runnable): () -> Unit
}

@OptIn(VersionFloorInternalApi::class)
internal object SdkGateSource : GateSource {
    override val decision: StateFlow<Decision> get() = Sdk.decision
    override val firstResolved: StateFlow<Boolean> get() = Sdk.firstResolved
    override val holdUntilFirstDecision: Boolean get() = Sdk.holdUntilFirstDecision()
    override val actions: VersionFloorActions = DefaultVersionFloorActions

    override fun cacheTtlSeconds(): Long? = Sdk.cacheTtlSeconds()

    override suspend fun check(force: Boolean) {
        Sdk.check(force)
    }

    override fun onProcessStart(block: Runnable): () -> Unit = VersionFloorPresenter.onProcessStart(block).let { handle -> { handle.remove() } }
}
