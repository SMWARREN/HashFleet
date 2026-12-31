package app.hashfleet.preview;

import java.util.Arrays;
import org.json.JSONArray;
import org.json.JSONObject;

/** Pure projection checks. No Activity, storage, network or invented readings. */
public final class FleetOverviewTrendProbe {
    private FleetOverviewTrendProbe() {}

    public static void main(String[] args) throws Exception {
        long now = 1_700_000_123_000L;
        JSONArray a = samples(now, 10, 1, true);
        JSONArray b = samples(now, 20, 2, false);
        // A CPU series is excluded by FleetOverviewTrend.load before projection. These two are the complete ASIC fleet.
        FleetTrendMath trend = project(Arrays.asList(a, b), false, now, 15);
        if (trend.asics != 2 || trend.points.length() != 15) throw new AssertionError("window");
        if (trend.start != FleetTrendMath.start(now, 15) || trend.end != now) throw new AssertionError("bounds");
        int complete = 0;
        long previous = 0;
        for (int i = 0; i < trend.points.length(); i++) {
            JSONObject row = trend.points.getJSONObject(i);
            long observed = row.getLong("observed");
            if (observed != trend.start + (i + 1) * FleetTrendMath.MINUTE || (previous > 0 && observed - previous != FleetTrendMath.MINUTE)) {
                throw new AssertionError("timestamp");
            }
            previous = observed;
            if (!row.has("rate")) continue;
            complete++;
            if (row.getDouble("rate") != 30) throw new AssertionError("sum " + row);
            if (row.has("watts") && observed != now) throw new AssertionError("invented power " + row);
        }
        JSONObject latest = trend.points.getJSONObject(trend.points.length() - 1);
        if (complete != 10 || !latest.has("rate") || latest.getDouble("watts") != 3) throw new AssertionError("coverage " + complete);
        // Passing a third series changes the expected fleet. Missing power on one series blanks the total.
        JSONArray partial = new JSONArray().put(new JSONObject().put("observed", now).put("rate", 5));
        FleetTrendMath gap = project(Arrays.asList(a, b, partial), false, now, 1);
        JSONObject recent = gap.points.getJSONObject(gap.points.length() - 1);
        if (gap.points.length() != 6 || recent.has("watts") || recent.getDouble("rate") != 35) {
            throw new AssertionError("gap " + gap.points);
        }
        JSONArray demo = new JSONArray().put(new JSONObject()
            .put("trend", new JSONArray().put(1).put(JSONObject.NULL).put(2))
            .put("watts", 12.5));
        FleetTrendMath sample = project(Arrays.asList(demo), true, now, 15);
        int powered = 0, rated = 0;
        for (int i = 0; i < sample.points.length(); i++) {
            JSONObject row = sample.points.getJSONObject(i);
            if (row.has("watts")) powered++;
            if (row.has("rate")) rated++;
        }
        if (powered != 1 || rated != 1 || sample.points.getJSONObject(sample.points.length() - 1).getDouble("rate") != 2
            || sample.points.getJSONObject(sample.points.length() - 1).getDouble("watts") != 12.5) {
            throw new AssertionError("demo power history powered=" + powered + " rated=" + rated);
        }
        for (int minutes : FleetTrendMath.WINDOWS) {
            JSONArray zeros = new JSONArray().put(new JSONObject().put("observed", now).put("rate", 0))
                .put(new JSONObject().put("observed", now + 1).put("rate", 500));
            FleetTrendMath window = project(Arrays.asList(zeros), false, now, minutes);
            if (window.start != now - minutes * 60_000L || window.points.getJSONObject(window.points.length() - 1).getDouble("rate") != 0) {
                throw new AssertionError("zero or future reading in " + minutes);
            }
        }
        JSONArray lagged = new JSONArray().put(new JSONObject().put("observed", now - 30_001).put("rate", 20));
        FleetTrendMath skew = project(Arrays.asList(a, lagged), false, now, 1440);
        if (skew.points.getJSONObject(23).has("rate")) throw new AssertionError("misaligned total");
        System.out.println("PASS all fleet windows, timestamps, gaps, skew, zero and one demo power snapshot");
    }

    private static FleetTrendMath project(java.util.List<JSONArray> samples, boolean demo, long now, int minutes) throws Exception {
        java.util.List<FleetTrendMath.Bins> all = FleetTrendMath.bins(samples.size(), now, minutes);
        for (int i = 0; i < samples.size(); i++) {
            JSONArray rows = samples.get(i);
            if (demo) FleetTrendMath.addDemo(all.get(i), rows.getJSONObject(0), now);
            else for (int j = 0; j < rows.length(); j++) FleetTrendMath.addSaved(all.get(i), rows.getJSONObject(j));
        }
        return new FleetTrendMath(all, now, minutes);
    }

    private static JSONArray samples(long now, double rate, double watts, boolean older) throws Exception {
        JSONArray rows = new JSONArray();
        for (int minute = 9; minute >= 0; minute--) {
            rows.put(new JSONObject().put("observed", now - minute * FleetTrendMath.MINUTE).put("rate", rate));
        }
        rows.put(new JSONObject().put("observed", now).put("rate", rate).put("watts", watts));
        if (older) rows.put(new JSONObject().put("observed", now - 20 * FleetTrendMath.MINUTE).put("rate", 99).put("watts", 99));
        return rows;
    }
}
