package dev.versionfloor;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertSame;
import static org.junit.Assert.assertTrue;

import android.app.Application;
import android.os.Looper;
import androidx.test.core.app.ApplicationProvider;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.After;
import org.junit.Test;
import org.junit.runner.RunWith;
import org.robolectric.RobolectricTestRunner;
import org.robolectric.Shadows;
import org.robolectric.annotation.Config;

/** Compiles and runs the public API from Java: no Kotlin-only constructs needed. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk = 34)
public class JavaApiTest {
    private static final String KEY = "vf_pub_a1B2c3D4e5F6g7H8i9J0k1L2";

    @After
    public void tearDown() {
        JavaTestSupport.tearDown();
    }

    @Test
    public void optionsBuilderAndDefaults() {
        VersionFloorOptions defaults = new VersionFloorOptions.Builder().build();
        assertEquals("https://check.versionfloor.invalid", defaults.getBaseUrl());
        assertEquals(5000L, defaults.getRequestTimeoutMillis());
        assertTrue(defaults.getAutoCheck());
        assertTrue(defaults.getEnabled());
        assertFalse(defaults.getHoldUntilFirstDecision());
        assertEquals(LogLevel.WARNING, defaults.getLogLevel());
        VersionFloorOptions custom = new VersionFloorOptions.Builder()
                .baseUrl("http://127.0.0.1:1").appVersion("1.0").buildNumber("1").locale("tr-TR")
                .requestTimeoutMillis(1000L).autoCheck(false).enabled(true)
                .holdUntilFirstDecision(true).logLevel(LogLevel.NONE).onError(e -> { }).build();
        assertEquals("tr-TR", custom.getLocale());
        assertTrue(custom.getHoldUntilFirstDecision());
    }

    @Test
    public void configureCheckListenerAndActions() throws Exception {
        String baseUrl = JavaTestSupport.serve("force_update.json");
        Application app = ApplicationProvider.getApplicationContext();
        VersionFloor.configure(app, KEY, new VersionFloorOptions.Builder()
                .baseUrl(baseUrl)
                .appVersion("2.0.1").buildNumber("57").autoCheck(false).build());
        VersionFloor.configure(app, KEY); // second call is ignored
        assertEquals(DecisionStatus.OK, VersionFloor.getDecision().getValue().getStatus());
        assertEquals(DecisionSource.FALLBACK, VersionFloor.getDecision().getValue().getSource());

        CopyOnWriteArrayList<String> events = new CopyOnWriteArrayList<>();
        ListenerHandle handle = VersionFloor.addDecisionListener(d -> events.add("listener " + d.getStatus()));
        VersionFloor.check(false, d -> events.add("callback " + d.getStatus()));
        VersionFloor.check(d -> events.add("callback2 " + d.getStatus()));
        for (int i = 0; i < 500 && events.size() < 3; i++) {
            Shadows.shadowOf(Looper.getMainLooper()).idle();
            Thread.sleep(10);
        }
        Shadows.shadowOf(Looper.getMainLooper()).idle();
        assertTrue(events.toString(), events.contains("listener FORCE_UPDATE"));
        assertTrue(events.toString(), events.contains("callback FORCE_UPDATE"));
        handle.remove();

        Decision decision = VersionFloor.getDecision().getValue();
        assertSame(DecisionStatus.FORCE_UPDATE, decision.getStatus());
        assertTrue(decision.getShouldPrompt());
        assertEquals("https://apps.apple.com/app/id123456789", decision.getUpdate().getStoreUrl());
        assertFalse(VersionFloor.openStore()); // no opener until TASK-069
        VersionFloor.dismissSoftUpdate();
        VersionFloor.reset();
        assertEquals(DecisionSource.FALLBACK, VersionFloor.getDecision().getValue().getSource());
    }
}
