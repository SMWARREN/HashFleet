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
        expectSections(demo.getJSONObject(0), false);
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
        expectSections(miner, false);
        JSONObject honest = reading(1, "{\"hashRate\":0,\"power\":0,\"temp\":-1,\"vrTemp\":0,"
                + "\"fanrpm\":0,\"fan2rpm\":0,\"current\":0,\"frequency\":500,"
                + "\"password\":\"private-test-marker\",\"stratumUser\":\"private-test-marker\","
                + "\"sharesAccepted\":10,\"sharesRejected\":0,\"version\":\"fixture\","
                + "\"macAddr\":\"02:00:00:00:00:11\",\"boardVersion\":\"test01\"}");
        expectSections(honest, true);
        if (value(honest, "Thermal & cooling", "Primary chip temp").contains("°C")
                || !value(honest, "Thermal & cooling", "Primary fan speed").startsWith("0 RPM")
                || !value(honest, "Thermal & cooling", "Secondary fan speed").startsWith("0 RPM")
                || !value(honest, "Electrical & clocks", "Regulator current (DC)").equals("0 mA")
                || !value(honest, "Electrical & clocks", "Power draw").equals("0.0 W")
                || !value(honest, "Hashrate & performance", "Rejected share rate").equals("0.00%")) {
            throw new AssertionError("missing versus zero");
        }
        if (honest.toString().contains("private-test-marker") || honest.toString().contains("password")
                || honest.toString().contains("stratumUser") || honest.toString().contains("02:00:00:00:00:11")) {
            throw new AssertionError("secret leaked");
        }
        JSONObject pool = reading(1, "{\"hashRate\":500,\"power\":12,\"temp\":40,\"version\":\"fixture\","
                + "\"macAddr\":\"02:00:00:00:00:11\",\"boardVersion\":\"test01\","
                + "\"isUsingFallbackStratum\":1,\"responseTime\":42.5,\"poolDifficulty\":16384,"
                + "\"responseShareBatch\":4,\"stratumPort\":3333,\"fallbackStratumPort\":3334,"
                + "\"stratumProtocol\":\"SV1\",\"stratumTLS\":true,\"poolConnectionInfo\":\"IPv4\","
                + "\"stratumURL\":\"stratum+tcp://user:private-test-marker@pool.example:3333\","
                + "\"fallbackStratumURL\":\"backup.example\",\"ssid\":\"private-test-marker\","
                + "\"wifiRSSI\":-61,\"uptimeSeconds\":3661,\"freeHeap\":204800,\"resetReason\":\"power_on\"}");
        if (!value(pool, "Pool & connection", "Using fallback").equals("Yes")
                || !value(pool, "Pool & connection", "Pool response time").equals("42.5 ms")
                || !value(pool, "Pool & connection", "Pool difficulty").equals("16.38K")
                || !value(pool, "Pool & connection", "Primary port").equals("3333")
                || !value(pool, "Pool & connection", "Fallback port").equals("3334")
                || !value(pool, "Pool & connection", "Primary protocol").equals("SV1")
                || !value(pool, "Pool & connection", "Primary TLS").equals("Enabled")
                || !value(pool, "Pool & connection", "Address family").equals("IPv4")
                || !value(pool, "System & firmware", "Wi-Fi signal").equals("-61 dBm")
                || !value(pool, "System & firmware", "Last reset reason").equals("power_on")
                || !value(pool, "System & firmware", "Board version").equals("test01")) {
            throw new AssertionError("pool or system row");
        }
        String encoded = pool.toString();
        for (String secret : new String[]{"private-test-marker", "pool.example", "backup.example", "ssid",
                "stratumURL", "02:00:00:00:00:11", "://"}) {
            if (encoded.contains(secret)) throw new AssertionError("identifier leaked: " + secret);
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
        System.out.println("PASS Android JNI: demo, LAN endpoints, miner and CPU readings, diagnostic rows, invalid shapes");
    }

    private static void expectSections(JSONObject reading, boolean zeroIsReported) throws Exception {
        JSONArray sections = reading.getJSONArray("sections");
        if (sections.length() != 5) throw new AssertionError("section count");
        String[] titles = {"Electrical & clocks", "Thermal & cooling", "Hashrate & performance",
                "Pool & connection", "System & firmware"};
        for (int i = 0; i < titles.length; i++) {
            if (!sections.getJSONObject(i).getString("title").equals(titles[i])) {
                throw new AssertionError("section order");
            }
        }
        String frequency = value(reading, "Electrical & clocks", "Frequency (configured)");
        String current = value(reading, "Hashrate & performance", "Hashrate (current)");
        String chip = value(reading, "Thermal & cooling", "Primary chip temp");
        if (frequency.isEmpty() || current.isEmpty() || chip.isEmpty()) throw new AssertionError("row missing");
        if (!zeroIsReported && (frequency.equals("0 MHz") || chip.equals("0 °C"))) {
            throw new AssertionError("absent field rendered as zero");
        }
        String energy = sections.getJSONObject(0).getJSONArray("notes").getString(0);
        String currentNote = sections.getJSONObject(0).getJSONArray("notes").getString(1);
        if (!energy.contains("Not an actual energy meter") || !currentNote.contains("not mains current")) {
            throw new AssertionError("disclaimer");
        }
    }

    private static String value(JSONObject reading, String title, String label) throws Exception {
        JSONArray sections = reading.getJSONArray("sections");
        for (int i = 0; i < sections.length(); i++) {
            JSONObject section = sections.getJSONObject(i);
            if (!section.getString("title").equals(title)) continue;
            JSONArray rows = section.getJSONArray("rows");
            for (int r = 0; r < rows.length(); r++) {
                JSONObject row = rows.getJSONObject(r);
                if (row.getString("label").equals(label)) return row.getString("value");
            }
        }
        throw new AssertionError("missing " + title + " / " + label);
    }
}
