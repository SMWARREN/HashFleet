package app.hashfleet.preview;

import java.lang.reflect.Method;
import java.nio.charset.StandardCharsets;
import org.json.JSONObject;

/** Test-only entry point for an unsigned emulator process using the host's loopback fixture. */
public final class VirtualProbe {
    private static final String HOST = "10.0.2.2:19389";

    private VirtualProbe() {}

    private static void check(int slot, JSONObject draft) throws Exception {
        boolean pool = slot == 0;
        Review.Settings before = Review.Settings.read(HOST, pool);
        draft.put("acknowledged", "yes");
        String payload = Fleet.swift(9, draft.toString().getBytes(StandardCharsets.UTF_8));
        if (!before.unchanged(Review.Settings.read(HOST, pool))) throw new AssertionError("unstable fixture");
        // Keep the device write boundary private in the app. Only exercise the test server.
        Method send = Review.class.getDeclaredMethod("sendAndVerify", String.class, Review.Settings.class,
                int.class, String.class);
        send.setAccessible(true);
        if (!Boolean.TRUE.equals(send.invoke(null, HOST, before, slot, payload))) throw new AssertionError("readback");
        Review.Settings after = Review.Settings.read(HOST, pool);
        if (before.unchanged(after) || !before.matches(after, slot, new JSONObject(payload))) {
            throw new AssertionError("Expected a changed and verified setting");
        }
    }

    public static void main(String[] args) throws Exception {
        JSONObject info = new JSONObject(new String(Fleet.get(Fleet.endpoint(HOST)), StandardCharsets.UTF_8));
        if (!"virtual-gamma".equals(info.getString("boardVersion")) || !"settings-lab-1".equals(info.getString("version"))
                || !"02:00:00:00:00:88".equals(info.getString("macAddr"))) throw new AssertionError("Not Virtual Gamma");
        check(-1, new JSONObject().put("kind", "cooling").put("target", "54"));
        check(0, new JSONObject().put("kind", "pool").put("slot", "0").put("server", "backup.invalid")
                .put("port", "3333").put("user", "demo"));
        System.out.println("PASS emulator: Swift drafts, cooling PATCH, pool PUT and both fresh readbacks");
    }
}
