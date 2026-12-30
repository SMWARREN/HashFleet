package app.hashfleet.preview;

import java.io.IOException;
import java.nio.charset.StandardCharsets;
import org.json.JSONArray;
import org.json.JSONObject;

/** Unsigned app_process fixture. No Activity, storage, network requests or live miners. */
public final class OfflineProbe {
    private OfflineProbe() {}

    private static JSONObject reading(int operation, String input) throws Exception {
        return new JSONObject(Fleet.swift(operation, input.getBytes(StandardCharsets.UTF_8)));
    }

    public static void main(String[] args) throws Exception {
        JSONArray demo = Fleet.demo();
        if (demo.length() != 3 || !demo.getJSONObject(0).getString("name").equals("Workshop Gamma")) {
            throw new AssertionError("demo");
        }
        if (!Fleet.endpoint("10.0.2.2:18388").toString().equals("http://10.0.2.2:18388/api/system/info")) {
            throw new AssertionError("endpoint");
        }
        for (String host : new String[]{"example.com", "8.8.8.8", "10.0.2.2/path", "10.0.2.256"}) {
            try {
                Fleet.endpoint(host);
                throw new AssertionError("accepted unexpected host");
            } catch (IOException expected) {
                // Only valid LAN endpoints are accepted.
            }
        }
        JSONObject miner = reading(1, "{\"hashRate\":1234,\"temp\":48,\"power\":19,\"version\":\"fixture\","
                + "\"macAddr\":\"02:00:00:00:00:11\",\"boardVersion\":\"test01\"}");
        if (miner.getDouble("rate") != 1234 || miner.getDouble("watts") != 19) {
            throw new AssertionError("reading");
        }
        JSONObject cpu = reading(12, "{\"hashrate\":{\"total\":[1250000000]}}");
        if (cpu.getDouble("rate") != 1.25) throw new AssertionError("CPU units");
        for (int operation : new int[]{1, 12}) {
            try {
                reading(operation, "{}");
                throw new AssertionError("accepted empty reading");
            } catch (IOException expected) {
                // Invalid shapes must fail before any display defaults are applied.
            }
        }
        System.out.println("PASS Android JNI: demo, LAN endpoints, miner and CPU readings, invalid shapes");
    }
}
