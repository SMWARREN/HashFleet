package app.hashfleet.preview;

import java.math.BigDecimal;
import java.math.MathContext;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Locale;
import org.json.JSONArray;
import org.json.JSONObject;

/** Display indices only: the roster, saved order and navigation identities never change. */
final class FleetOverviewOrder {
    static final String[] OPTIONS = {"Saved order", "Name", "Address", "Hashrate", "Power", "Temperature", "Accepted shares", "Uptime", "Firmware"};
    private static final String[] KEYS = {"", "", "", "rate", "watts", "temp", "accepted", "uptime", "firmware"};

    static List<Integer> indices(JSONArray fleet, String[] names, String[] addresses, String search,
                                 int sort, boolean descending, Comparator<String> textOrder) {
        List<Integer> rows = new ArrayList<>();
        String query = search.trim().toLowerCase(Locale.ROOT);
        for (int i = 0; i < names.length; i++) {
            if (names[i].toLowerCase(Locale.ROOT).contains(query) || addresses[i].toLowerCase(Locale.ROOT).contains(query)) rows.add(i);
        }
        if (sort == 0) return rows;
        rows.sort((i, j) -> {
            JSONObject a = fleet.optJSONObject(i), b = fleet.optJSONObject(j);
            if (sort == 1 || sort == 2 || sort == 8) {
                String left = sort == 1 ? names[i] : sort == 2 ? addresses[i] : a.optString(KEYS[sort], "").trim();
                String right = sort == 1 ? names[j] : sort == 2 ? addresses[j] : b.optString(KEYS[sort], "").trim();
                return compare(left.isEmpty() ? null : left, right.isEmpty() ? null : right, descending, textOrder);
            }
            BigDecimal left = number(a, sort), right = number(b, sort);
            return compare(left, right, descending, BigDecimal::compareTo);
        }); // List.sort is stable, including ties and missing fields.
        return rows;
    }

    private static <T> int compare(T a, T b, boolean descending, Comparator<T> comparator) {
        if (a == null || b == null) return a == b ? 0 : a == null ? 1 : -1;
        return descending ? comparator.compare(b, a) : comparator.compare(a, b);
    }

    private static BigDecimal number(JSONObject row, int sort) {
        Object value = row.opt(KEYS[sort]);
        if (!(value instanceof Number)) return null;
        try {
            BigDecimal result = new BigDecimal(value.toString());
            if (result.signum() < 0) return null;
            if (sort == 6 || sort == 7) result.longValueExact();
            return result;
        } catch (ArithmeticException | NumberFormatException invalid) { return null; }
    }

    /** Accept only unsigned difficulty values with an optional SI suffix. Never echo device text. */
    static BigDecimal share(String raw) {
        if (raw.length() > 40) return null;
        String value = raw.trim().toUpperCase(Locale.ROOT);
        if (!value.matches("[0-9]+(?:\\.[0-9]+)?[KMGTPE]?")) return null;
        int suffix = "KMGTPE".indexOf(value.charAt(value.length() - 1));
        if (suffix < 0) return new BigDecimal(value);
        return new BigDecimal(value.substring(0, value.length() - 1)).scaleByPowerOfTen(3 * (suffix + 1));
    }

    static String best(JSONArray fleet) {
        BigDecimal best = null;
        for (int i = 0; i < fleet.length(); i++) {
            JSONObject row = fleet.optJSONObject(i);
            if (row == null || row.optBoolean("cpu")) continue;
            BigDecimal v = share(row.optString("best", ""));
            if (v != null && (best == null || v.compareTo(best) > 0)) best = v;
        }
        if (best == null) return "Not reported";
        String[] units = {"", "K", "M", "G", "T", "P", "E"};
        int unit = 0;
        while (best.compareTo(BigDecimal.valueOf(1000)) >= 0 && unit < units.length - 1) {
            best = best.movePointLeft(3);
            unit++;
        }
        return best.round(new MathContext(4)).stripTrailingZeros().toPlainString() + units[unit];
    }
}
