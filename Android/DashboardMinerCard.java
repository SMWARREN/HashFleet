package app.hashfleet.preview;

import android.content.res.ColorStateList;
import android.view.Gravity;
import android.view.View;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;
import java.math.BigDecimal;
import java.util.Set;
import org.json.JSONObject;

/** The summary is a detail link. Its sibling buttons remain independent touch and TalkBack targets. */
final class DashboardMinerCard {
    private DashboardMinerCard() {}

    static void add(MainActivity a, LinearLayout parent, boolean columns, boolean second, int index,
                    JSONObject item, DashboardSummary summary, Set<String> expanded) {
        LinearLayout box = a.column();
        box.setBackground(a.rounded(a.surface, a.border));
        box.setPadding(a.dp(12), a.dp(7), a.dp(12), a.dp(2));
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(columns ? 0 : -1, -2, columns ? 1 : 0);
        params.topMargin = a.dp(8);
        if (columns && second) params.setMarginStart(a.dp(8));
        parent.addView(box, params);

        DashboardTarget target = new DashboardTarget(index, a.demo ? null : a.hosts.get(index));
        boolean cpu = a.isCPU(index);
        String name = a.nameAt(index);
        JSONObject metrics = item.optJSONObject("metrics");
        LinearLayout link = a.column();
        link.setMinimumHeight(a.dp(48));
        box.addView(link, -1, -2);
        link.setFocusable(true);
        link.setOnClickListener(v -> navigate(a, target, "fleet"));
        LinearLayout headline = a.row(link);
        TextView title = a.text(headline, name, 17, a.ink, true);
        title.setLayoutParams(new LinearLayout.LayoutParams(0, -2, 1));
        if (metrics != null && !a.narrow) rate(a, headline, metrics);
        TextView next = a.text(headline, "›", 20, a.accent, true);
        next.setPaddingRelative(a.dp(5), 0, 0, 0);
        next.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
        if (metrics == null) {
            a.text(link, target.host != null && a.latest.containsKey(target.host) ?
                "Unavailable · Check address and Wi-Fi" : "Connecting…", 14, a.quiet, false);
        } else {
            if (a.narrow) rate(a, link, metrics);
            String status = "Yes".equals(reading(metrics, "Mining paused")) ? "Paused" : a.demo ? "Sample" : "Reporting";
            a.text(link, status + "  ·  " + (cpu ? "XMRig CPU · Read only" :
                sensor(metrics, "Power") + "  ·  " + sensor(metrics, "ASIC")), 14, a.quiet, false);
            if (!a.demo && !a.prefs.getBoolean("compact", false)) a.text(link, "Read at " + item.optString("time"), 13, a.accent, false);
            if (!cpu) allocation(a, link, summary, index);
        }

        LinearLayout details = a.column();
        box.addView(details, -1, -2);
        LinearLayout actions = a.narrow ? a.column() : a.row(box);
        if (a.narrow) box.addView(actions, -1, -2);
        if (metrics != null) {
            Button disclosure = button(a, actions, "More readings", name);
            showMetrics(a, details, disclosure, metrics, cpu, expanded.contains(target.key), name);
            disclosure.setOnClickListener(v -> {
                boolean open = !expanded.remove(target.key);
                if (open) expanded.add(target.key);
                showMetrics(a, details, disclosure, metrics, cpu, open, name);
            });
        }
        button(a, actions, "History", name).setOnClickListener(v -> navigate(a, target, "History"));
        if (!a.demo && !cpu) button(a, actions, "Controls", name).setOnClickListener(v -> navigate(a, target, "Miner tools"));
    }

    private static void rate(MainActivity a, LinearLayout parent, JSONObject metrics) {
        a.text(parent, reading(metrics, "Hashrate"), 20, a.ink, true).setFontFeatureSettings("'tnum'");
    }

    private static String sensor(JSONObject metrics, String key) {
        String value = reading(metrics, key);
        return "Not reported".equals(value) ? key + " not reported" : value;
    }

    private static void allocation(MainActivity a, LinearLayout link, DashboardSummary summary, int index) {
        LinearLayout line = a.row(link);
        BigDecimal percent = summary.percent(index);
        if (percent != null) {
            ProgressBar bar = new ProgressBar(a, null, android.R.attr.progressBarStyleHorizontal);
            bar.setMax(1000);
            bar.setProgress(percent.movePointRight(1).intValue());
            bar.setProgressTintList(ColorStateList.valueOf(a.accent));
            bar.setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
            LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(a.dp(42), a.dp(6));
            params.setMarginEnd(a.dp(8));
            line.addView(bar, params);
        }
        a.text(line, summary.allocation(index), 13, a.quiet, false);
    }

    private static Button button(MainActivity a, LinearLayout parent, String title, String name) {
        Button button = new Button(a, null, android.R.attr.borderlessButtonStyle);
        button.setText(title);
        button.setContentDescription(title + " for " + name);
        button.setAllCaps(false);
        button.setLetterSpacing(0);
        button.setTextSize(14);
        button.setTextColor(a.accent);
        button.setMinWidth(0);
        button.setMinHeight(a.dp(48));
        button.setPadding(a.dp(3), 0, a.dp(3), 0);
        if (a.narrow) {
            button.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
            parent.addView(button, -1, -2);
        } else a.flex(parent, button);
        return button;
    }

    private static void showMetrics(MainActivity a, LinearLayout details, Button button, JSONObject metrics,
                                    boolean cpu, boolean open, String name) {
        String label = open ? "Fewer readings" : "More readings";
        button.setText(label);
        button.setContentDescription(label + " for " + name);
        details.setVisibility(open ? View.VISIBLE : View.GONE);
        if (!open || details.getChildCount() != 0) return;
        if (!cpu) for (String key : new String[]{"Efficiency", "Fan", "Regulator", "Frequency"})
            a.pair(details, key, reading(metrics, key));
        for (String key : new String[]{"Uptime", "Accepted", "Rejected", "Mining paused"})
            a.pair(details, key, reading(metrics, key));
    }

    private static String reading(JSONObject metrics, String key) {
        return metrics.isNull(key) ? "Not reported" : metrics.optString(key);
    }

    private static void navigate(MainActivity a, DashboardTarget target, String page) {
        if (!a.active || !"fleet".equals(a.page) || a.selected >= 0) return;
        int index = target.resolve(a.demo, a.samples.length(), a.hosts);
        if (index < 0 || ("Miner tools".equals(page) && (a.demo || a.isCPU(index)))) return;
        if ("fleet".equals(page)) a.open(index);
        else {
            a.selected = index;
            a.showPage(page);
        }
    }
}
