package app.hashfleet.preview;

import android.content.SharedPreferences;
import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/**
 * Private on-device history for the Android preview.
 * Demo readings are never written. Removing a miner deletes only its local rows.
 * Call record, forget and the page methods from the main thread.
 */
public final class Journal {
    static final String PREFS = "journal";
    static final int SAMPLE_LIMIT = 288;
    static final int EVENT_LIMIT = 64;
    static final int ACTIVITY_LIMIT = 48;
    static final long OFFLINE_AFTER_MS = 90_000L;
    static final long REPEAT_COOLDOWN_MS = 30 * 60 * 1000L;
    static final long STALE_READING_MS = 10 * 60 * 1000L;

    private Journal() {}

    /** One success or failure for a saved miner. An empty object is a failure and is not charted. */
    public static void record(MainActivity activity, String host, JSONObject item) {
        if (activity == null || activity.demo || host == null || host.isEmpty() || item == null) return;
        recordVerified(activity,host,item);
    }
    static void recordVerified(android.content.Context activity,String host,JSONObject item) {
        Store store = Store.load(activity);
        Miner miner = store.miner(host);
        long now = now(item);
        boolean live = item.has("metrics") || item.has("rate") || item.has("watts") || item.has("temp");
        if (!live) {
            if (miner.wasLive && now - miner.lastSeen >= OFFLINE_AFTER_MS) {
                store.activity.add(0, event("offline", host, "No current reading", now));
                miner.wasLive = false;
            }
            trim(store);
            store.save(activity);
            Alerts.deliver(activity, store, host, now);
            return;
        }
        JSONObject sample = sample(item, now);
        if (sample != null) {
            Archive.save(activity,host,sample);
            if (!item.optBoolean("cpu")) EnergyHistory.record(activity, host, sample);
            miner.hours.add(sample, System.currentTimeMillis());
            miner.samples.add(sample);
            while (miner.samples.size() > SAMPLE_LIMIT) miner.samples.remove(0);
        }
        boolean returned = miner.seen && !miner.wasLive;
        miner.seen = true;
        miner.wasLive = true;
        miner.lastSeen = now;
        if (returned) store.activity.add(0, event("online", host, "Reading resumed", now));
        consider(store, miner, host, item, sample, now);
        trim(store);
        store.save(activity);
        Alerts.deliver(activity, store, host, now);
    }

    public static void forget(MainActivity activity, String host) {
        if (activity == null || host == null) return;
        Store store = Store.load(activity);
        store.miners.remove(host);
        Archive.erase(activity,host);
        EnergyHistory.erase(activity, host);
        dropHost(store.activity, host);
        dropHost(store.achievements, host);
        store.save(activity);
    }

    /** Saved samples for one fleet index, oldest first. Demo indexes return the in-memory trend only. */
    public static JSONArray samples(MainActivity activity, int index) {
        JSONArray out = new JSONArray();
        if (activity == null) return out;
        try {
            if (activity.demo) {
                JSONArray readings = activity.readings();
                if (index < 0 || index >= readings.length()) return out;
                JSONObject item = readings.optJSONObject(index);
                JSONArray trend = item == null ? null : item.optJSONArray("trend");
                if (trend == null) return out;
                double watts = item.optDouble("watts", Double.NaN);
                double temp = item.optDouble("temp", Double.NaN);
                long end = now(item);
                for (int i = 0; i < trend.length(); i++) {
                    if (trend.isNull(i)) continue;
                    JSONObject point = new JSONObject();
                    point.put("rate", trend.optDouble(i));
                    if (!Double.isNaN(watts)) point.put("watts", watts);
                    if (!Double.isNaN(temp)) point.put("temp", temp);
                    point.put("observed", end - (long) (trend.length() - 1 - i) * 10_000L);
                    point.put("demo", true);
                    out.put(point);
                }
                return out;
            }
            if (index < 0 || index >= activity.hosts.size()) return out;
            Miner miner = Store.load(activity).miner(activity.hosts.get(index));
            for (JSONObject sample : miner.samples) out.put(new JSONObject(sample.toString()));
        } catch (JSONException ignored) {
            return new JSONArray();
        }
        return out;
    }

    public static void history(MainActivity activity, int index) {
        if (activity == null) return;
        String name = activity.nameAt(index);
        JSONArray points = samples(activity, index);
        activity.text(activity.body, name, 28, activity.ink, true).setAccessibilityHeading(true);
        activity.text(activity.body, activity.demo
            ? "Sample trend. Nothing is saved from the demo."
            : points.length() + " saved readings on this phone", 14, activity.accent, true);
        long now = System.currentTimeMillis();
        HistoryPanel.trend(activity, points, activity.isCPU(index), now);
        activityStrip(activity, index, points, now);
        Archive.controls(activity,index,points);
        if (points.length() == 0) {
            activity.text(activity.card(), activity.demo ? "No sample readings." : "No saved history yet. A reading is kept only after a successful check.", 16, activity.ink, false);
            return;
        }
        summarize(activity, points, activity.isCPU(index));
        int shown = Math.min(points.length(), 8);
        android.widget.LinearLayout list = activity.card();
        activity.text(list, "Latest readings", 17, activity.ink, true).setAccessibilityHeading(true);
        for (int i = points.length() - 1; i >= points.length() - shown; i--) {
            JSONObject point = points.optJSONObject(i);
            if (point == null) continue;
            activity.pair(list, clock(point.optLong("observed")),
                activity.isCPU(index) && point.has("rate") ? Archive.rate(point.optDouble("rate"),true) : number(point, "rate", " GH/s") + "  " + number(point, "watts", " W") + "  " + number(point, "temp", " C"));
        }
    }

    /** Adds the same 24-hour card to miner detail without navigating or starting a check. */
    public static void activityStrip(MainActivity activity, int index) {
        if (activity == null || index < 0 || index >= (activity.demo ? activity.samples.length() : activity.hosts.size())) return;
        JSONArray points = activity.demo ? samples(activity, index) : null;
        activityStrip(activity, index, points, System.currentTimeMillis());
    }

    private static void activityStrip(MainActivity activity, int index, JSONArray points, long now) {
        HistoryHours hours;
        if (activity.demo) {
            hours = new HistoryHours();
            for (int i = 0; i < points.length(); i++) {
                JSONObject sample = points.optJSONObject(i);
                if (sample != null) hours.add(sample, now);
            }
        } else {
            hours = Store.load(activity).miner(activity.hosts.get(index)).hours;
        }
        HistoryPanel.activity(activity, hours.window(now), now, activity.isCPU(index));
    }

    public static void achievements(MainActivity activity) {
        if (activity == null) return;
        activity.text(activity.body, "Achievements", 28, activity.ink, true);
        if (activity.demo) {
            activity.text(activity.body, "Demo milestones are samples and are not saved.", 14, activity.accent, true);
            show(activity, demoAchievements(activity), true);
            return;
        }
        Store store = Store.load(activity);
        activity.text(activity.body, store.achievements.size() + " saved on this phone", 14, activity.accent, true);
        show(activity, store.achievements, false);
    }

    public static void activity(MainActivity activity) {
        if (activity == null) return;
        activity.text(activity.body, "Activity", 28, activity.ink, true);
        if (activity.demo) {
            activity.text(activity.body, "Demo activity is not a device log.", 14, activity.accent, true);
            show(activity, demoActivity(), true);
            return;
        }
        Store store = Store.load(activity);
        activity.text(activity.body, "Saved changes from readings on this phone", 14, activity.accent, true);
        show(activity, store.activity, false);
    }

    public static void alerts(MainActivity activity) {
        Alerts.page(activity);
    }

    private static void consider(Store store, Miner miner, String host, JSONObject item, JSONObject sample, long now) {
        double best = positive(item, "best");
        if (best > miner.best) {
            boolean repeat = miner.bestNotified > 0 && Math.abs(best - miner.bestNotified) < Math.max(1.0, best * 0.0001);
            if (!repeat) {
                miner.best = best;
                miner.bestNotified = best;
                JSONObject row = event("best_share", host, "New best share " + trim(best), now);
                put(row, "difficulty", best);
                store.achievements.add(0, row);
                store.activity.add(0, copy(row, "activity"));
            }
        } else if (best > 0 && miner.best == 0) miner.best = best;
        int blocks = count(item, "blocks");
        if (blocks > miner.blocks) {
            int found = miner.blocks < 0 ? 1 : blocks - miner.blocks;
            miner.blocks = blocks;
            JSONObject row = event("block_found", host, found == 1 ? "Block counter increased" : found + " new block counts", now);
            put(row, "blocks", blocks);
            store.achievements.add(0, row);
            store.activity.add(0, copy(row, "activity"));
        } else if (blocks >= 0 && miner.blocks < 0) miner.blocks = blocks;
        int accepted = count(item, "accepted");
        if (accepted >= 0) miner.accepted = accepted;
        if (sample == null) return;
        double temp = sample.optDouble("temp", Double.NaN);
        double watts = sample.optDouble("watts", Double.NaN);
        if (!miner.tempSeen) {
            miner.tempSeen = !Double.isNaN(temp);
            miner.tempHot = !Double.isNaN(temp) && temp >= store.tempThreshold;
            if (miner.tempHot) miner.tempAlertAt = now;
        } else if (!Double.isNaN(temp) && temp >= store.tempThreshold && !miner.tempHot
            && now - miner.tempAlertAt >= REPEAT_COOLDOWN_MS) {
            miner.tempHot = true;
            miner.tempAlertAt = now;
            store.activity.add(0, event("temperature", host, "Chip at " + trim(temp) + " C", now));
        } else if (!Double.isNaN(temp) && temp < store.tempThreshold) miner.tempHot = false;
        if (!miner.powerSeen) {
            miner.powerSeen = !Double.isNaN(watts);
            miner.powerHot = !Double.isNaN(watts) && watts >= store.powerThreshold;
            if (miner.powerHot) miner.powerAlertAt = now;
        } else {
            boolean hot = !Double.isNaN(watts) && watts >= store.powerThreshold;
            if (hot && !miner.powerHot && now - miner.powerAlertAt >= REPEAT_COOLDOWN_MS) {
                miner.powerHot = true;
                miner.powerAlertAt = now;
                store.activity.add(0, event("power", host, "Power at " + trim(watts) + " W", now));
            } else if (!hot && miner.powerHot && !Double.isNaN(watts)) {
                miner.powerHot = false;
                store.activity.add(0, event("power_normal", host, "Power back to " + trim(watts) + " W", now));
            }
        }
    }

    private static JSONObject sample(JSONObject item, long now) {
        double rate = finite(item, "rate");
        double watts = finite(item, "watts");
        double temp = finite(item, "temp");
        if (Double.isNaN(rate) && Double.isNaN(watts) && Double.isNaN(temp)) return null;
        long observed = item.has("observed") ? item.optLong("observed", now) : now;
        if (observed <= 0 || Math.abs(now - observed) > STALE_READING_MS) observed = now;
        JSONObject sample = new JSONObject();
        if (!Double.isNaN(rate) && rate >= 0) put(sample, "rate", rate);
        if (!Double.isNaN(watts) && watts >= 0) put(sample, "watts", watts);
        if (!Double.isNaN(temp) && temp > 0 && temp <= 200) put(sample, "temp", temp);
        if (sample.length() == 0) return null;
        int accepted = count(item, "accepted");
        if (accepted >= 0) put(sample, "accepted", accepted);
        double best = positive(item, "best");
        if (best > 0) put(sample, "best", trim(best));
        int blocks = count(item, "blocks");
        if (blocks >= 0) put(sample, "blocks", blocks);
        put(sample, "observed", observed);
        return sample;
    }

    private static void summarize(MainActivity activity, JSONArray points, boolean cpu) {
        double rate = 0, watts = 0, temp = 0;
        int rates = 0, powers = 0, temps = 0;
        double best = 0;
        int accepted = -1, blocks = -1;
        for (int i = 0; i < points.length(); i++) {
            JSONObject point = points.optJSONObject(i);
            if (point == null) continue;
            if (point.has("rate")) { rate += point.optDouble("rate"); rates++; }
            if (point.has("watts")) { watts += point.optDouble("watts"); powers++; }
            if (point.has("temp")) { temp += point.optDouble("temp"); temps++; }
            best = Math.max(best, positive(point, "best"));
            if (point.has("accepted")) accepted = Math.max(accepted, point.optInt("accepted", -1));
            if (point.has("blocks")) blocks = Math.max(blocks, point.optInt("blocks", -1));
        }
        android.widget.LinearLayout card = activity.card();
        activity.text(card, "All retained readings", 17, activity.ink, true).setAccessibilityHeading(true);
        activity.pair(card, "Average hashrate", rates == 0 ? "Not reported" : Archive.rate(rate / rates,cpu));
        activity.pair(card, "Average power", powers == 0 ? "Not reported" : trim(watts / powers) + " W");
        activity.pair(card, "Average chip", temps == 0 ? "Not reported" : trim(temp / temps) + " C");
        activity.pair(card, "Best share", best > 0 ? trim(best) : "Not reported");
        activity.pair(card, "Accepted", accepted >= 0 ? Integer.toString(accepted) : "Not reported");
        activity.pair(card, "Blocks", blocks >= 0 ? Integer.toString(blocks) : "Not reported");
    }

    private static void show(MainActivity activity, List<JSONObject> rows, boolean demo) {
        if (rows.isEmpty()) {
            activity.text(activity.card(), "Nothing saved yet.", 16, activity.ink, false);
            return;
        }
        int shown = Math.min(rows.size(), 24);
        for (int i = 0; i < shown; i++) {
            JSONObject row = rows.get(i);
            android.widget.LinearLayout card = activity.card();
            activity.text(card, title(row.optString("kind")), 16, activity.ink, true);
            activity.text(card, row.optString("host", "Miner") + (demo ? "  ·  Sample" : ""), 13, activity.quiet, false);
            activity.text(card, row.optString("detail", ""), 15, activity.ink, false);
            activity.text(card, clock(row.optLong("observed")), 13, activity.accent, false);
        }
    }

    private static List<JSONObject> demoAchievements(MainActivity activity) {
        List<JSONObject> rows = new ArrayList<>();
        try {
            JSONArray readings = activity.readings();
            for (int i = 0; i < readings.length(); i++) {
                JSONObject item = readings.optJSONObject(i);
                if (item == null) continue;
                String name = activity.nameAt(i);
                double best = positive(item, "best");
                if (best > 0) {
                    JSONObject row = event("best_share", name, "Sample best share " + trim(best), now(item));
                    row.put("demo", true);
                    rows.add(row);
                }
            }
        } catch (JSONException ignored) { return rows; }
        return rows;
    }

    private static List<JSONObject> demoActivity() {
        List<JSONObject> rows = new ArrayList<>();
        rows.add(event("demo", "Demo fleet", "Sample activity only. No miner was contacted.", System.currentTimeMillis()));
        return rows;
    }

    private static JSONObject event(String kind, String host, String detail, long observed) {
        JSONObject row = new JSONObject();
        put(row, "kind", kind);
        put(row, "host", host);
        put(row, "detail", detail);
        put(row, "observed", observed);
        return row;
    }

    private static JSONObject copy(JSONObject row, String list) {
        try { return new JSONObject(row.toString()).put("list", list); }
        catch (JSONException e) { return row; }
    }

    private static void dropHost(List<JSONObject> rows, String host) {
        Iterator<JSONObject> cursor = rows.iterator();
        while (cursor.hasNext()) if (host.equals(cursor.next().optString("host"))) cursor.remove();
    }

    private static void trim(Store store) {
        while (store.achievements.size() > EVENT_LIMIT) store.achievements.remove(store.achievements.size() - 1);
        while (store.activity.size() > ACTIVITY_LIMIT) store.activity.remove(store.activity.size() - 1);
    }

    private static String title(String kind) {
        if ("best_share".equals(kind)) return "Best share";
        if ("block_found".equals(kind)) return "Block counter";
        if ("offline".equals(kind)) return "No reading";
        if ("online".equals(kind)) return "Reading resumed";
        if ("temperature".equals(kind)) return "Temperature";
        if ("power".equals(kind)) return "High power";
        if ("power_normal".equals(kind)) return "Power normal";
        if ("demo".equals(kind)) return "Demo";
        return "Update";
    }

    private static String number(JSONObject item, String key, String unit) {
        if (!item.has(key) || item.isNull(key)) return "--";
        return trim(item.optDouble(key)) + unit;
    }

    static String trim(double value) {
        if (!Double.isFinite(value)) return "Not reported";
        if (Math.abs(value - Math.rint(value)) < 0.05) return Long.toString(Math.round(value));
        return String.format(java.util.Locale.US, "%.1f", value);
    }

    private static String clock(long epoch) {
        if (epoch <= 0) return "Time not reported";
        return java.text.DateFormat.getDateTimeInstance(java.text.DateFormat.SHORT, java.text.DateFormat.SHORT)
            .format(new java.util.Date(epoch));
    }

    private static long now(JSONObject item) {
        long observed = item == null ? 0 : item.optLong("observed", 0);
        return observed > 0 ? observed : System.currentTimeMillis();
    }

    private static double finite(JSONObject item, String key) {
        if (item == null || !item.has(key) || item.isNull(key)) return Double.NaN;
        double value = item.optDouble(key, Double.NaN);
        return Double.isFinite(value) ? value : Double.NaN;
    }

    private static double positive(JSONObject item, String key) {
        if (item == null) return 0;
        double value = item.optDouble(key, Double.NaN);
        if (Double.isFinite(value) && value > 0) return value;
        try {
            String text = item.optString(key, "");
            if (text.isEmpty()) return 0;
            value = Double.parseDouble(text.replace(",", ""));
            return Double.isFinite(value) && value > 0 ? value : 0;
        } catch (NumberFormatException ignored) { return 0; }
    }

    private static int count(JSONObject item, String key) {
        if (item == null || !item.has(key) || item.isNull(key)) return -1;
        if (item.opt(key) instanceof Number) return Math.max(-1, item.optInt(key, -1));
        try { return Integer.parseInt(item.optString(key, "").replace(",", "")); }
        catch (NumberFormatException ignored) { return -1; }
    }

    private static void put(JSONObject item, String key, Object value) {
        try { item.put(key, value); } catch (JSONException ignored) { }
    }

    static final class Miner {
        final HistoryHours hours = new HistoryHours();
        final List<JSONObject> samples = new ArrayList<>();
        boolean seen, wasLive, powerHot, powerSeen, tempHot, tempSeen;
        long lastSeen, tempAlertAt, powerAlertAt;
        double best, bestNotified;
        int blocks = -1, accepted = -1;

        JSONObject encode() throws JSONException {
            JSONObject item = new JSONObject();
            JSONArray rows = new JSONArray();
            for (JSONObject sample : samples) rows.put(sample);
            item.put("samples", rows);
            item.put("hours", hours.encode());
            item.put("seen", seen);
            item.put("live", wasLive);
            item.put("tempSeen", tempSeen);
            item.put("tempHot", tempHot);
            item.put("powerSeen", powerSeen);
            item.put("powerHot", powerHot);
            item.put("lastSeen", lastSeen);
            item.put("tempAlertAt", tempAlertAt);
            item.put("powerAlertAt", powerAlertAt);
            item.put("best", best);
            item.put("bestNotified", bestNotified);
            item.put("blocks", blocks);
            item.put("accepted", accepted);
            return item;
        }

        static Miner decode(JSONObject item) {
            Miner miner = new Miner();
            if (item == null) return miner;
            JSONArray rows = item.optJSONArray("samples");
            if (rows != null) for (int i = 0; i < rows.length() && miner.samples.size() < SAMPLE_LIMIT; i++) {
                JSONObject sample = rows.optJSONObject(i);
                if (sample != null && sample.has("observed")) miner.samples.add(sample);
            }
            long now = System.currentTimeMillis();
            JSONArray hours = item.optJSONArray("hours");
            if (hours == null) {
                // Legacy journals have no aggregates. Seed once using only retained observations.
                for (JSONObject sample : miner.samples) miner.hours.add(sample, now);
            } else {
                miner.hours.restore(hours, now);
            }
            miner.seen = item.optBoolean("seen");
            miner.wasLive = item.optBoolean("live");
            miner.powerHot = item.optBoolean("powerHot");
            miner.powerSeen = item.optBoolean("powerSeen");
            miner.tempHot = item.optBoolean("tempHot");
            miner.tempSeen = item.optBoolean("tempSeen");
            miner.lastSeen = item.optLong("lastSeen");
            miner.tempAlertAt = item.optLong("tempAlertAt");
            miner.powerAlertAt = item.optLong("powerAlertAt");
            miner.best = item.optDouble("best");
            miner.bestNotified = item.optDouble("bestNotified");
            miner.blocks = item.optInt("blocks", -1);
            miner.accepted = item.optInt("accepted", -1);
            return miner;
        }
    }

    static final class Store {
        final java.util.LinkedHashMap<String, Miner> miners = new java.util.LinkedHashMap<>();
        final List<JSONObject> achievements = new ArrayList<>();
        final List<JSONObject> activity = new ArrayList<>();
        boolean temperature = true, power = true, offline = true, achievementsOn = true;
        double tempThreshold = 75, powerThreshold = 120;
        int schema = 1;

        Miner miner(String host) {
            Miner miner = miners.get(host);
            if (miner == null) { miner = new Miner(); miners.put(host, miner); }
            return miner;
        }

        static Store load(android.content.Context activity) {
            Store store = new Store();
            String raw = activity.getSharedPreferences(PREFS, 0).getString("state", "");
            if (raw == null || raw.isEmpty()) return store;
            try {
                JSONObject root = new JSONObject(raw);
                store.schema = root.optInt("schema", 1);
                store.temperature = root.optBoolean("temperature", true);
                store.power = root.optBoolean("power", true);
                store.offline = root.optBoolean("offline", true);
                store.achievementsOn = root.optBoolean("achievements", true);
                store.tempThreshold = bounded(root.optDouble("tempThreshold", 75), 40, 120, 75);
                store.powerThreshold = bounded(root.optDouble("powerThreshold", 120), 10, 2000, 120);
                JSONObject saved = root.optJSONObject("miners");
                if (saved != null) {
                    JSONArray names = saved.names();
                    if (names != null) for (int i = 0; i < names.length() && store.miners.size() < 16; i++) {
                        String host = names.optString(i);
                        if (!host.isEmpty()) store.miners.put(host, Miner.decode(saved.optJSONObject(host)));
                    }
                }
                read(root.optJSONArray("achievements"), store.achievements, EVENT_LIMIT);
                read(root.optJSONArray("activity"), store.activity, ACTIVITY_LIMIT);
            } catch (JSONException ignored) { return new Store(); }
            return store;
        }

        void save(android.content.Context screen) {
            try {
                JSONObject root = new JSONObject();
                root.put("schema", 1);
                root.put("temperature", temperature);
                root.put("power", power);
                root.put("offline", offline);
                root.put("achievements", achievementsOn);
                root.put("tempThreshold", tempThreshold);
                root.put("powerThreshold", powerThreshold);
                JSONObject saved = new JSONObject();
                int kept = 0;
                for (java.util.Map.Entry<String, Miner> entry : miners.entrySet()) {
                    if (kept++ >= 16) break;
                    saved.put(entry.getKey(), entry.getValue().encode());
                }
                root.put("miners", saved);
                root.put("achievements", write(achievements));
                root.put("activity", write(activity));
                SharedPreferences.Editor editor = screen.getSharedPreferences(PREFS, 0).edit();
                editor.putString("state", root.toString());
                editor.apply();
            } catch (JSONException ignored) { }
        }

        private static void read(JSONArray rows, List<JSONObject> into, int limit) {
            if (rows == null) return;
            for (int i = 0; i < rows.length() && into.size() < limit; i++) {
                JSONObject row = rows.optJSONObject(i);
                if (row != null && row.has("kind") && row.has("observed")) into.add(row);
            }
        }

        private static JSONArray write(List<JSONObject> rows) {
            JSONArray out = new JSONArray();
            for (JSONObject row : rows) out.put(row);
            return out;
        }

        private static double bounded(double value, double low, double high, double fallback) {
            return Double.isFinite(value) && value >= low && value <= high ? value : fallback;
        }
    }
}
