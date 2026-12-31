package app.hashfleet.preview;

import java.util.List;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** Clock-bucket fleet totals. Callers exclude CPU and never invent a missing sensor. */
final class FleetTrendMath {
    static final long MINUTE = 60_000L;
    static final int[] WINDOWS = {1, 15, 60, 300, 1440};

    static final class Bins {
        final long[][] times;
        final double[][] values;
        final long start, end, bucket;
        Bins(long start, long end, long bucket, int count) {
            this.start = start;
            this.end = end;
            this.bucket = bucket;
            times = new long[2][count];
            values = new double[2][count];
        }
        void add(long time, double rate, double watts) {
            if (time <= 0 || time < start || time > end) return;
            // Right-closed buckets include both endpoints of the requested window.
            int bin = (int)(Math.max(0L, time - start - 1) / bucket);
            if (bin < 0 || bin >= times[0].length) return;
            record(0, bin, time, rate);
            record(1, bin, time, watts);
        }
        private void record(int metric, int bin, long time, double v) {
            if (Double.isFinite(v) && v >= 0 && time >= times[metric][bin]) {
                values[metric][bin] = v;
                times[metric][bin] = time;
            }
        }
    }

    final int minutes;
    final long bucket, start, end;
    final JSONArray points = new JSONArray();
    final int asics;

    static int window(int index) {
        return WINDOWS[index < 0 || index >= WINDOWS.length ? 1 : index];
    }

    static long bucket(int minutes) {
        if (minutes == 1) return 10_000L;
        if (minutes <= 15) return MINUTE;
        if (minutes <= 60) return 5 * MINUTE;
        if (minutes <= 300) return 15 * MINUTE;
        return 60 * MINUTE;
    }

    static long start(long now, int minutes) {
        return now - minutes * MINUTE;
    }

    static List<Bins> bins(int series, long now, int minutes) {
        List<Bins> all = new java.util.ArrayList<>();
        long size = bucket(minutes);
        int count = (int)(minutes * MINUTE / size);
        for (int i = 0; i < series; i++) all.add(new Bins(start(now, minutes), now, size, count));
        return all;
    }

    static void addSaved(Bins miner, JSONObject p) {
        if (p != null) miner.add(p.optLong("observed"), p.optDouble("rate", Double.NaN), p.optDouble("watts", Double.NaN));
    }

    static void addDemo(Bins miner, JSONObject row, long now) throws JSONException {
        JSONArray trend = row.optJSONArray("trend");
        if (trend != null) for (int j = 0; j < trend.length(); j++) {
            // Pinned offline demo has one hashrate point every ten seconds, oldest first.
            miner.add(now - (trend.length() - 1L - j) * 10_000L, trend.optDouble(j, Double.NaN), Double.NaN);
        }
        // Only one power snapshot is supplied. Do not manufacture a power history.
        miner.add(now, Double.NaN, row.optDouble("watts", Double.NaN));
    }

    FleetTrendMath(List<Bins> miners, long now, int minutes) throws JSONException {
        this.minutes = minutes;
        bucket = bucket(minutes);
        start = start(now, minutes);
        end = now;
        asics = miners.size();
        int count = (int)(minutes * MINUTE / bucket);
        for (int i = 0; i < count; i++) {
            JSONObject row = new JSONObject().put("observed", start + (i + 1) * bucket);
            for (int metric = 0; metric < 2; metric++) {
                double sum = 0;
                long first = Long.MAX_VALUE, last = 0;
                int reporting = 0;
                for (Bins miner : miners) if (miner.times[metric][i] > 0) {
                    first = Math.min(first, miner.times[metric][i]);
                    last = Math.max(last, miner.times[metric][i]);
                    sum += miner.values[metric][i];
                    reporting++;
                }
                // A partial total can look like a drop to zero; leave incomplete buckets blank.
                if (reporting > 0 && reporting == asics && last - first <= 30_000 && Double.isFinite(sum)) {
                    row.put(metric == 0 ? "rate" : "watts", sum);
                }
            }
            points.put(row);
        }
    }
}
