package app.hashfleet.preview;

import android.app.AlertDialog;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.text.DateFormat;
import java.text.SimpleDateFormat;
import java.util.Date;
import java.util.Locale;
import java.util.TimeZone;
import org.json.JSONArray;

/** Native, read-only history controls. Selection belongs to the displayed snapshot, not a global or saved miner. */
final class HistoryPanel {
    private static final String[] WINDOWS = {"Last minute", "Last 15 minutes", "Last hour", "Last 5 hours", "Last 24 hours"};
    private static final int[] MINUTES = {1, 15, 60, 300, 1440};
    private static final String[] METRICS = {"Hashrate", "Power", "Temperature"};
    private static final String[] KEYS = {"rate", "watts", "temp"};
    private final MainActivity a;
    private final boolean cpu;
    private final JSONArray points;
    private final long end;
    private final LinearLayout plot;
    private final Button windowButton, metricButton;
    private int window = 1, metric;

    static void trend(MainActivity a, JSONArray points, boolean cpu, long now) {
        new HistoryPanel(a, points, cpu, now).update();
    }

    private HistoryPanel(MainActivity a, JSONArray points, boolean cpu, long now) {
        this.a = a;
        this.points = points;
        this.cpu = cpu;
        this.end = now;
        LinearLayout card = a.card();
        heading(a, card, "Reading history");
        windowButton = chooser(card, "Time window", WINDOWS, true);
        metricButton = cpu ? null : chooser(card, "Metric", METRICS, false);
        plot = a.column();
        card.addView(plot);
    }

    private Button chooser(LinearLayout card, String title, String[] options, boolean range) {
        Button button = new Button(a);
        button.setAllCaps(false);
        button.setMinHeight(a.dp(48));
        button.setOnClickListener(v -> new AlertDialog.Builder(a).setTitle(title)
            .setSingleChoiceItems(options, range ? window : metric, (dialog, i) -> {
                if (range) window = i; else metric = i;
                update();
                dialog.dismiss();
            }).setNegativeButton("Cancel", null).show());
        card.addView(button, -1, -2);
        return button;
    }

    private void update() {
        windowButton.setText("Time window: " + WINDOWS[window]);
        if (metricButton != null) metricButton.setText("Metric: " + METRICS[metric]);
        plot.removeAllViews();
        heading(a, plot, METRICS[metric] + " trend");
        // The demo fixture supplies a rate trend, not a time series of chip temperatures or power.
        if (a.demo && metric != 0) {
            a.text(plot, "No sample history for this metric. Choose Hashrate to see the sample trend.", 15, a.quiet, false);
            return;
        }
        long start = end - MINUTES[window] * 60_000L;
        HistorySeries series = new HistorySeries(points, KEYS[metric], start, end);
        if (series.count == 0) {
            a.text(plot, "No readings for this metric in this window.", 15, a.quiet, false);
            return;
        }
        Spark chart = new Spark(a, series.points, KEYS[metric], start, end);
        chart.setContentDescription(METRICS[metric] + ", " + WINDOWS[window] + ", " + series.count
            + " readings. Latest: " + display(series.latest) + ". Range: " + display(series.low) + " to " + display(series.high));
        plot.addView(chart, -1, a.dp(96));
        DateFormat time = DateFormat.getDateTimeInstance(DateFormat.SHORT, DateFormat.SHORT);
        a.text(plot, time.format(new Date(start)) + " to " + time.format(new Date(end)), 13, a.quiet, false);
        a.text(plot, a.demo ? "Sample hashrate. Not a saved log."
            : "Retained readings only. Breaks mark missing values or more than two minutes between checks.", 13, a.quiet, false);
        a.pair(plot, "Readings in window", Integer.toString(series.count));
        a.pair(plot, "Latest", display(series.latest));
        a.pair(plot, "Minimum", display(series.low));
        a.pair(plot, "Average", display(series.mean));
        a.pair(plot, "Maximum", display(series.high));
    }

    private String display(double value) {
        if (metric == 0) return rate(value, cpu);
        return magnitude(value) + (metric == 1 ? " W" : " °C");
    }

    private static String magnitude(double v) {
        return v > 0 && v < 0.1 ? String.format(Locale.US, "%.3g", v) : Journal.trim(v);
    }

    private static String rate(double gh, boolean cpu) {
        return cpu ? magnitude(gh * 1e9) + " H/s" : magnitude(gh) + " GH/s";
    }

    private static void heading(MainActivity a, LinearLayout parent, String text) {
        a.text(parent, text, 18, a.ink, true).setAccessibilityHeading(true);
    }

    static void activity(MainActivity a, HistoryHours.Bucket[] hours, long now, boolean cpu) {
        LinearLayout card = a.card();
        heading(a, card, "Mining activity");
        a.text(card, (a.demo ? "Sample · " : "") + "Last 24 clock hours (UTC), oldest first", 14, a.quiet, false);
        double typical = HistoryHours.typical(hours);
        int zero = 0, missing = 0;
        String[] descriptions = new String[hours.length];
        DateFormat hour = new SimpleDateFormat("EEE HH:mm 'UTC'", Locale.getDefault());
        hour.setTimeZone(TimeZone.getTimeZone("UTC"));
        long first = now / HistoryHours.HOUR_MS - hours.length + 1;
        LinearLayout line = null;
        String[] marks = {"·", "0", "▂", "▄", "▆", "█"};
        for (int i = 0; i < hours.length; i++) {
            if (i % (a.narrow ? 6 : 12) == 0) {
                line = a.row(card);
                line.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS);
            }
            HistoryHours.Bucket b = hours[i];
            int level = HistoryHours.level(b, typical);
            if (level < 0) missing++; else if (level == 0) zero++;
            String state = level < 0 ? "No readings" : level == 0 ? "Zero hashrate" : "Hashing, average " + rate(b.mean, cpu);
            descriptions[i] = hour.format(new Date((first + i) * HistoryHours.HOUR_MS)) + ": " + state
                + (b == null ? "" : ", " + b.count + (b.count == 1 ? " reading" : " readings"));
            TextView cell = a.text(line, marks[level + 1], 14, level > 0 ? a.accent : a.quiet, false);
            cell.setGravity(Gravity.CENTER);
            cell.setMinHeight(a.dp(24));
            cell.setBackground(a.rounded(a.surface, a.border));
            LinearLayout.LayoutParams size = new LinearLayout.LayoutParams(0, -2, 1);
            size.setMargins(a.dp(1), a.dp(2), a.dp(1), a.dp(2));
            cell.setLayoutParams(size);
        }
        a.text(card, "Hashing " + (hours.length - missing - zero) + " of 24 hours. " + zero + " with zero hashrate. "
            + missing + " with no readings.", 15, a.ink, true);
        a.text(card, "· No readings    0 Reported zero    Bars: average relative to typical hashing hours", 13, a.quiet, false);
        a.action(card, "View hourly readings", false, () -> new AlertDialog.Builder(a).setTitle("Mining activity by hour")
            .setItems(descriptions, null).setPositiveButton("Close", null).show());
    }
}
