package app.hashfleet.preview;

import android.widget.LinearLayout;
import java.util.Locale;
import org.json.JSONArray;
import org.json.JSONObject;

/** Present only specific fields from the Swift diagnostic projection, never the device payload. */
final class MinerHighlights {
    private MinerHighlights() {}

    static void add(MainActivity a, JSONObject item) {
        LinearLayout shares = a.card();
        a.text(shares, "Share quality", 18, a.ink, true).setAccessibilityHeading(true);
        a.pair(shares, "Best share", item.optString("best", "Not reported"));
        a.pair(shares, "Session best", item.optString("sessionBest", "Not reported"));
        double accepted = item.optDouble("accepted", Double.NaN);
        double rejected = item.optDouble("rejected", Double.NaN);
        double total = accepted + rejected;
        a.pair(shares, "Accepted share rate", total > 0 && Double.isFinite(total)
            ? String.format(Locale.US, "%.2f%%", accepted / total * 100) : "Not enough readings");
        if (item.has("blocks")) a.pair(shares, "Blocks reported", item.optString("blocks"));
        JSONArray sections = item.optJSONArray("sections");
        if (sections == null) return;
        for (int i = 0; i < sections.length(); i++) {
            JSONObject section = sections.optJSONObject(i);
            if (section == null || !"Pool & connection".equals(section.optString("title"))) continue;
            JSONArray rows = section.optJSONArray("rows");
            if (rows == null) return;
            LinearLayout pool = a.card();
            a.text(pool, "Pool connection", 18, a.ink, true).setAccessibilityHeading(true);
            for (int row = 0; row < rows.length(); row++) {
                JSONObject reading = rows.optJSONObject(row);
                if (reading == null) continue;
                String key = reading.optString("label");
                if (key.equals("Using fallback") || key.equals("Pool response time") || key.equals("Pool difficulty")) {
                    a.pair(pool, key, reading.optString("value", "Not reported"));
                }
            }
        }
    }
}
