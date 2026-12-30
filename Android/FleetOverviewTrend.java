package app.hashfleet.preview;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** One projected series, no second history store. Sum each ASIC's latest observation per clock minute. */
final class FleetOverviewTrend {
    static final int MINUTES = 15;
    static final long MINUTE = 60_000L;
    final long start, end;
    final JSONArray points = new JSONArray();
    final int asics;

    static final class Bins {
        final long[][] times = new long[2][MINUTES];
        final double[][] values = new double[2][MINUTES];
        final long start, end;
        Bins(long start, long end) { this.start = start; this.end = end; }
        void add(long time, double rate, double watts) {
            if (time <= 0 || time < start || time > end) return;
            int bin = (int)((time - start) / MINUTE);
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

    static long start(long now) { return (now / MINUTE - MINUTES + 1) * MINUTE; }

    static FleetOverviewTrend load(MainActivity a, JSONArray fleet, long now) throws JSONException {
        // Only one journal decode for the whole fleet. Demo never opens local history.
        Journal.Store store = a.demo ? null : Journal.Store.load(a);
        java.util.List<Bins> all = new java.util.ArrayList<>();
        for (int i = 0; i < fleet.length(); i++) {
            if (a.isCPU(i)) continue; // Do not sum incompatible algorithms.
            Bins miner = new Bins(start(now), now);
            all.add(miner);
            if (a.demo) {
                JSONObject row = fleet.getJSONObject(i);
                JSONArray trend = row.optJSONArray("trend");
                if (trend != null) for (int j = 0; j < trend.length(); j++) {
                    // Pinned offline demo has one hashrate point every ten seconds, oldest first.
                    miner.add(now - (trend.length() - 1L - j) * 10_000L, trend.optDouble(j, Double.NaN), Double.NaN);
                }
                // Only one power snapshot is supplied. Do not manufacture a power history.
                miner.add(now, Double.NaN, row.optDouble("watts", Double.NaN));
            } else {
                Journal.Miner saved = store.miners.get(a.hosts.get(i));
                if (saved != null) for (JSONObject p : saved.samples) {
                    miner.add(p.optLong("observed"), p.optDouble("rate", Double.NaN), p.optDouble("watts", Double.NaN));
                }
            }
        }
        return new FleetOverviewTrend(all, now);
    }

    FleetOverviewTrend(java.util.List<Bins> miners, long now) throws JSONException {
        start = start(now);
        end = now;
        asics = miners.size();
        for (int i = 0; i < MINUTES; i++) {
            JSONObject row = new JSONObject().put("observed", start + i * MINUTE);
            for (int metric = 0; metric < 2; metric++) {
                double sum = 0;
                int count = 0;
                for (Bins miner : miners) if (miner.times[metric][i] > 0) {
                    sum += miner.values[metric][i];
                    count++;
                }
                // A partial total can look like a drop to zero; leave incomplete buckets blank.
                if (count > 0 && count == asics && Double.isFinite(sum)) row.put(metric == 0 ? "rate" : "watts", sum);
            }
            points.put(row);
        }
    }
}
