package app.hashfleet.preview;

import java.util.Arrays;
import java.util.TreeMap;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** At most 24 UTC clock-hour averages per miner, independent of the shorter raw sample ring. */
final class HistoryHours {
    static final int HOURS = 24;
    static final long HOUR_MS = 3_600_000L;
    private final TreeMap<Long, Bucket> hours = new TreeMap<>();

    static final class Bucket {
        int count;
        double mean;
    }

    void add(JSONObject point, long now) {
        long time = point.optLong("observed", 0);
        double rate = point.optDouble("rate", Double.NaN);
        if (time <= 0 || time > now || !Double.isFinite(rate) || rate < 0) return;
        long hour = time / HOUR_MS;
        if (hour <= now / HOUR_MS - HOURS) return;
        Bucket bucket = hours.computeIfAbsent(hour, key -> new Bucket());
        if (bucket.count < Integer.MAX_VALUE) bucket.mean += (rate - bucket.mean) / ++bucket.count;
        while (hours.size() > HOURS) hours.pollFirstEntry();
    }

    Bucket[] window(long now) {
        Bucket[] result = new Bucket[HOURS];
        long first = now / HOUR_MS - HOURS + 1;
        for (int i = 0; i < HOURS; i++) result[i] = hours.get(first + i);
        return result;
    }

    static double typical(Bucket[] window) {
        double[] rates = new double[window.length];
        int size = 0;
        for (Bucket bucket : window) if (bucket != null && bucket.mean > 0) rates[size++] = bucket.mean;
        if (size == 0) return 0;
        Arrays.sort(rates, 0, size);
        int mid = size / 2;
        return size % 2 == 1 ? rates[mid] : rates[mid - 1] + (rates[mid] - rates[mid - 1]) / 2;
    }

    /** No reading (-1), reported zero (0), and four positive levels relative to typical. */
    static int level(Bucket bucket, double typical) {
        if (bucket == null) return -1;
        if (bucket.mean == 0) return 0;
        double fraction = bucket.mean / typical;
        return fraction < 0.5 ? 1 : fraction < 0.8 ? 2 : fraction < 0.95 ? 3 : 4;
    }

    JSONArray encode() throws JSONException {
        JSONArray rows = new JSONArray();
        for (java.util.Map.Entry<Long, Bucket> entry : hours.entrySet()) {
            Bucket b = entry.getValue();
            rows.put(new JSONObject().put("hour", entry.getKey()).put("count", b.count).put("mean", b.mean));
        }
        return rows;
    }

    void restore(JSONArray rows, long now) {
        for (int i = 0; i < Math.min(rows.length(), HOURS); i++) {
            JSONObject row = rows.optJSONObject(i);
            if (row == null) continue;
            long hour = row.optLong("hour", -1);
            int count = row.optInt("count", 0);
            double mean = row.optDouble("mean", Double.NaN);
            if (hour <= now / HOUR_MS - HOURS || hour > now / HOUR_MS || count < 1 || !Double.isFinite(mean) || mean < 0) continue;
            Bucket bucket = new Bucket();
            bucket.count = count;
            bucket.mean = mean;
            hours.put(hour, bucket);
        }
    }
}
