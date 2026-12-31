package app.hashfleet.preview;

import android.content.Context;
import android.content.SharedPreferences;
import android.widget.LinearLayout;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneId;
import java.time.format.DateTimeFormatter;
import java.util.Locale;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** Seven rolling local calendar days per saved miner. Never copy simulated samples into storage. */
final class EnergyHistory {
    private EnergyHistory() {}

    private static SharedPreferences store(Context c, String host) {
        return c.getSharedPreferences("power-minutes-" + host, Context.MODE_PRIVATE);
    }

    static void erase(Context c, String host) { store(c, host).edit().clear().apply(); }

    private static DailyPower.Bucket load(SharedPreferences prefs, String day) {
        DailyPower.Bucket bucket = new DailyPower.Bucket();
        String stored = prefs.getString(day, null);
        if (stored == null) return bucket;
        try {
            JSONObject row = new JSONObject(stored);
            bucket.lastMinute = row.getLong("last");
            bucket.count = row.getInt("count");
            bucket.mean = row.getDouble("mean");
            bucket.minutes = row.getInt("minutes");
            bucket.wattMinutes = row.getDouble("total");
            return bucket;
        } catch (JSONException invalid) { return new DailyPower.Bucket(); }
    }

    static synchronized void record(Context c, String host, JSONObject sample) {
        long time = sample.optLong("observed");
        if (time <= 0 || time > System.currentTimeMillis() || sample.optBoolean("demo")) return;
        LocalDate date = Instant.ofEpochMilli(time).atZone(ZoneId.systemDefault()).toLocalDate();
        if (date.isBefore(LocalDate.now().minusDays(6))) return;
        String key = date.toString();
        SharedPreferences prefs = store(c, host);
        DailyPower.Bucket bucket = load(prefs, key);
        if (!bucket.record(time, sample.optDouble("watts", Double.NaN))) return;
        SharedPreferences.Editor edit = prefs.edit();
        if (!prefs.contains(key)) {
            String oldest = LocalDate.now().minusDays(6).toString();
            for (String old : prefs.getAll().keySet()) if (old.compareTo(oldest) < 0) edit.remove(old);
        }
        try {
            JSONObject row = new JSONObject().put("last", bucket.lastMinute).put("count", bucket.count)
                .put("mean", bucket.mean).put("minutes", bucket.minutes).put("total", bucket.wattMinutes);
            edit.putString(key, row.toString()).apply();
        } catch (JSONException invalid) { edit.remove(key).apply(); }
    }

    static void show(MainActivity a, String price, String currency) {
        JSONArray fleet = a.readings();
        int miners = 0;
        Double rate = price.isEmpty() ? null : Double.valueOf(price);
        LinearLayout panel = a.card();
        a.text(panel, "Efficiency by miner", 19, a.ink, true).setAccessibilityHeading(true);
        for (int i = 0; i < fleet.length(); i++) {
            if (a.isCPU(i)) continue;
            miners++;
            JSONObject item = fleet.optJSONObject(i);
            JSONObject metrics = item.optJSONObject("metrics");
            String efficiency = metrics == null ? "Not reported" : metrics.optString("Efficiency", "Not reported");
            a.pair(panel, a.nameAt(i), efficiency);
            double watts = item.optDouble("watts", Double.NaN);
            if (Double.isFinite(watts) && watts >= 0) {
                double kWh = watts * 24 / 1000;
                a.text(panel, String.format(Locale.US, "%.3f kWh/day", kWh) + cost(kWh, rate, currency), 14, a.quiet, false);
            }
        }
        if (miners == 0) { a.text(panel, "No ASIC miners", 15, a.quiet, false); return; }
        if (a.demo) {
            a.text(panel, "Simulated projections only. Daily energy requires recorded power readings.", 14, a.quiet, false);
            return;
        }
        LinearLayout days = a.card();
        a.text(days, "Daily energy · 7 days", 19, a.ink, true).setAccessibilityHeading(true);
        a.text(days, "Local days at capture. Gaps are excluded. Average power requires 90% coverage.", 14, a.quiet, false);
        ZoneId zone = ZoneId.systemDefault();
        Instant now = Instant.now();
        LocalDate today = now.atZone(zone).toLocalDate();
        DateTimeFormatter format = DateTimeFormatter.ofPattern("EEE MMM d");
        for (int offset = 0; offset < 7; offset++) {
            DailyPower.Day day = new DailyPower.Day(today.minusDays(offset), zone, now, miners);
            for (int i = 0; i < a.hosts.size(); i++) if (!a.isCPU(i)) {
                day.add(load(store(a, a.hosts.get(i)), day.date.toString()));
            }
            String title = offset == 0 ? "Today" : day.date.format(format);
            a.pair(days, title, day.covered == 0 ? "No readings" : String.format(Locale.US, "%.4f kWh", day.kWh));
            if (day.covered == 0) continue;
            String summary = String.format(Locale.US, "%.1f%% coverage", day.coverage() * 100);
            if (Double.isFinite(day.averageWatts())) summary += String.format(Locale.US, " · %.1f W average", day.averageWatts());
            else summary += " · Partial";
            a.text(days, summary + cost(day.kWh, rate, currency), 14, a.quiet, false);
        }
    }

    private static String cost(double kWh, Double price, String currency) {
        return price == null ? "" : String.format(Locale.US, " · %.2f %s", kWh * price, currency);
    }
}
