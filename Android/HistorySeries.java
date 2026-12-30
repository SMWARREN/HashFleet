package app.hashfleet.preview;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import org.json.JSONArray;
import org.json.JSONObject;

/** A closed time window; missing sensor values do not contribute to the extrema or mean. */
final class HistorySeries {
    final JSONArray points = new JSONArray();
    int count;
    double low = Double.POSITIVE_INFINITY, high = Double.NEGATIVE_INFINITY, mean, latest;

    HistorySeries(JSONArray source, String key, long start, long end) {
        List<JSONObject> rows = new ArrayList<>();
        for (int i = 0; i < source.length(); i++) {
            JSONObject p = source.optJSONObject(i);
            long t = p == null ? 0 : p.optLong("observed", 0);
            if (t > 0 && t >= start && t <= end) rows.add(p);
        }
        rows.sort(Comparator.comparingLong(p -> p.optLong("observed")));
        for (JSONObject p : rows) {
            points.put(p); // Keep missing metric observations to break chart segments.
            double v = value(p, key);
            if (!Double.isFinite(v)) continue;
            low = Math.min(v, low);
            high = Math.max(v, high);
            mean += (v - mean) / ++count;
            latest = v;
        }
    }

    static double value(JSONObject point, String key) {
        double v = point == null ? Double.NaN : point.optDouble(key, Double.NaN);
        return Double.isFinite(v) && v >= 0 && (!"temp".equals(key) || (v > 0 && v <= 200)) ? v : Double.NaN;
    }
}
