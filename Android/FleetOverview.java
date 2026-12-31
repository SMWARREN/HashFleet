package app.hashfleet.preview;

import android.app.AlertDialog;
import android.content.res.Configuration;
import android.icu.text.Collator;
import android.icu.text.RuleBasedCollator;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.widget.*;
import java.io.IOException;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

/** Presentation state only. Changing a control never saves a roster or starts a refresh. */
final class FleetOverview {
    private String query = "";
    private int sort, window = 1;
    private boolean descending, power;
    private boolean grid = true;
    private final Set<String> expanded = new HashSet<>();
    private FleetTrendMath cached;

    void reset() { query = ""; sort = 0; window = 1; descending = false; power = false; cached = null; expanded.clear(); }
    void save(Bundle state) {
        state.putString("fleet.query", query);
        state.putInt("fleet.sort", sort);
        state.putInt("fleet.window", window);
        state.putBoolean("fleet.descending", descending);
        state.putBoolean("fleet.power", power);
        state.putBoolean("fleet.grid", grid);
        state.putStringArrayList("fleet.expanded", new ArrayList<>(expanded));
    }
    void restore(Bundle state) {
        query = state.getString("fleet.query", "");
        sort = state.getInt("fleet.sort");
        if (sort < 0 || sort >= FleetOverviewOrder.OPTIONS.length) sort = 0;
        window = state.getInt("fleet.window", 1);
        if (window < 0 || window >= HistoryPanel.WINDOWS.length) window = 1;
        descending = state.getBoolean("fleet.descending");
        power = state.getBoolean("fleet.power");
        grid = state.getBoolean("fleet.grid", true);
        List<String> saved = state.getStringArrayList("fleet.expanded");
        expanded.clear();
        if (saved != null) expanded.addAll(saved);
    }

    DashboardSummary hero(MainActivity a, JSONArray fleet) throws JSONException, IOException {
        DashboardSummary summary = new DashboardSummary(fleet.length());
        JSONArray asics = new JSONArray();
        for (int i = 0; i < fleet.length(); i++) {
            JSONObject item = fleet.getJSONObject(i);
            // A CPU awaiting its first poll doesn't yet have a cpu flag in its reading.
            boolean cpu = a.isCPU(i);
            if (!cpu) asics.put(item);
            summary.add(i, cpu, item.optJSONObject("metrics") != null, item.opt("rate"),
                item.opt("accepted"), item.opt("rejected"), fallback(item));
        }
        JSONObject stats = Fleet.totals(asics);
        LinearLayout card = a.card();
        a.highlight(card);
        a.text(card, stats.getString("rate"), 34, a.ink, true).setFontFeatureSettings("'tnum'");
        a.text(card, a.demo ? "Sample fleet hashrate" : "ASIC hashrate", 14, a.accent, true);
        LinearLayout kpis = a.narrow ? card : a.row(card);
        kpi(a, kpis, "Reporting", summary.reporting + " of " + fleet.length());
        kpi(a, kpis, "Power", stats.getString("power"));
        kpi(a, kpis, "Efficiency", stats.getString("efficiency"));
        if (!a.demo) a.text(card, stats.getString("coverage"), 13, a.quiet, false);
        return summary;
    }

    private void kpi(MainActivity a, LinearLayout parent, String title, String value) {
        if (a.narrow) {
            a.pair(parent, title, value);
            return;
        }
        LinearLayout cell = a.column();
        a.flex(parent, cell);
        a.text(cell, value, 16, a.ink, true).setFontFeatureSettings("'tnum'");
        a.text(cell, title, 13, a.quiet, false);
    }

    // Consume the bridge's filtered status, never a pool URL, worker name or credential.
    private String fallback(JSONObject item) {
        JSONArray sections = item.optJSONArray("sections");
        for (int s = 0; sections != null && s < sections.length(); s++) {
            JSONObject section = sections.optJSONObject(s);
            if (section == null || !"Pool & connection".equals(section.optString("title"))) continue;
            JSONArray rows = section.optJSONArray("rows");
            for (int r = 0; rows != null && r < rows.length(); r++) {
                JSONObject row = rows.optJSONObject(r);
                if (row != null && "Using fallback".equals(row.optString("label"))) return row.optString("value");
            }
        }
        return "";
    }

    void poolSummary(MainActivity a, DashboardSummary summary) {
        if (summary.asics == 0) return;
        LinearLayout card = a.card();
        a.text(card, "Pool & shares", 20, a.ink, true).setAccessibilityHeading(true);
        a.text(card, a.demo ? "Offline sample · ASIC counters" : "Latest reported ASIC counters", 14, a.quiet, false);
        a.pair(card, "Accepted", summary.accepted.display(summary.asics));
        a.pair(card, "Rejected", summary.rejected.display(summary.asics));
        a.pair(card, "Using fallback", summary.fallbackKnown == 0 ? "Not reported" :
            summary.fallbackYes + " of " + summary.fallbackKnown + " reporting" +
            (summary.fallbackKnown == summary.asics ? "" : " (" + (summary.asics - summary.fallbackKnown) + " unknown)"));
    }

    private boolean wide(MainActivity a) {
        Configuration c = a.getResources().getConfiguration();
        return c.screenWidthDp / Math.max(1f, c.fontScale) >= 600;
    }

    void miners(MainActivity a, JSONArray fleet, DashboardSummary summary) throws JSONException {
        List<Integer> visible = minerHeader(a, fleet);
        boolean columns = wide(a) && grid && visible.size() > 1;
        LinearLayout parent = a.body;
        for (int position = 0; position < visible.size(); position++) {
            boolean second = position % 2 != 0;
            if (columns && !second) {
                parent = a.row(a.body);
                parent.setGravity(Gravity.TOP);
            }
            int index = visible.get(position);
            DashboardMinerCard.add(a, parent, columns, second, index, fleet.getJSONObject(index), summary, expanded);
        }
        if (columns && visible.size() % 2 != 0) a.flex(parent, new Space(a));
    }

    List<Integer> minerHeader(MainActivity a, JSONArray fleet) {
        String[] names = new String[fleet.length()], addresses = new String[fleet.length()];
        for (int i = 0; i < names.length; i++) {
            names[i] = a.nameAt(i);
            addresses[i] = a.demo ? "" : a.hosts.get(i);
        }
        Collator collator = Collator.getInstance();
        collator.setStrength(Collator.SECONDARY);
        if (collator instanceof RuleBasedCollator) ((RuleBasedCollator)collator).setNumericCollation(true);
        List<Integer> rows = FleetOverviewOrder.indices(fleet, names, addresses, query, sort, descending, collator::compare);
        String count = query.isEmpty() ? "" + rows.size() : rows.size() + " of " + names.length;
        LinearLayout header = a.narrow ? a.column() : a.row(a.body);
        if (a.narrow) a.body.addView(header);
        header.setPadding(0, a.dp(10), 0, 0);
        TextView heading = a.text(header, "Miners (" + count + ")", 20, a.ink, true);
        heading.setAccessibilityHeading(true);
        if (!a.narrow) heading.setLayoutParams(new LinearLayout.LayoutParams(0, -2, 1));
        a.action(header, "Sort & search", false, () -> options(a));
        if (wide(a)) a.action(header, grid ? "View: Grid" : "View: List", false, () -> { grid = !grid; a.render(); });
        if (sort != 0 || !query.isEmpty()) {
            a.text(a.body, (query.isEmpty() ? "" : "Search: " + query + " · ") + FleetOverviewOrder.OPTIONS[sort]
                + (sort == 0 ? "" : descending ? " · Descending" : " · Ascending"), 14, a.quiet, false);
        }
        if (rows.isEmpty()) a.action(a.body, "No matching miners · Clear search", false, () -> { query = ""; a.render(); });
        return rows;
    }

    private void options(MainActivity a) {
        ScrollView scroll = new ScrollView(a);
        LinearLayout form = a.column();
        form.setPadding(a.dp(18), a.dp(8), a.dp(18), a.dp(8));
        scroll.addView(form);
        EditText search = new EditText(a);
        search.setId(View.generateViewId());
        a.text(form, "Search miners", 16, a.ink, true).setLabelFor(search.getId());
        search.setSingleLine(true);
        search.setHint(a.demo ? "Sample name" : "Name or address");
        search.setFilters(new android.text.InputFilter[]{new android.text.InputFilter.LengthFilter(128)});
        search.setText(query);
        form.addView(search);
        Spinner picker = new Spinner(a);
        picker.setId(View.generateViewId());
        a.text(form, "Sort by", 16, a.ink, true).setLabelFor(picker.getId());
        ArrayAdapter<String> items = new ArrayAdapter<>(a, android.R.layout.simple_spinner_item, FleetOverviewOrder.OPTIONS);
        items.setDropDownViewResource(android.R.layout.simple_spinner_dropdown_item);
        picker.setAdapter(items);
        picker.setSelection(sort);
        picker.setMinimumHeight(a.dp(48));
        form.addView(picker);
        CheckBox reverse = new CheckBox(a);
        reverse.setText("Descending"); reverse.setChecked(descending);
        reverse.setMinHeight(a.dp(48));
        form.addView(reverse);
        picker.setOnItemSelectedListener(new AdapterView.OnItemSelectedListener() {
            public void onItemSelected(AdapterView<?> parent, View view, int pos, long id) { reverse.setEnabled(pos != 0); }
            public void onNothingSelected(AdapterView<?> parent) { reverse.setEnabled(false); }
        });
        new AlertDialog.Builder(a).setTitle("Sort and search miners").setView(scroll)
            .setNegativeButton("Cancel", null).setNeutralButton("Reset", (d, w) -> {
                query = ""; sort = 0; descending = false; a.render();
            }).setPositiveButton("Apply", (d, w) -> {
                query = search.getText().toString().trim(); sort = picker.getSelectedItemPosition();
                descending = sort > 0 && reverse.isChecked(); a.render();
            }).show();
    }

    void trend(MainActivity a, JSONArray fleet) throws JSONException {
        long now = System.currentTimeMillis();
        int minutes = FleetTrendMath.window(window);
        // During parallel polls keep the last chart until all callbacks have finished writing the journal.
        if (cached == null || cached.minutes != minutes || a.demo || a.pending == 0) {
            cached = FleetOverviewTrend.load(a, fleet, now, minutes);
        }
        LinearLayout card = a.card();
        a.text(card, "Fleet trend", 20, a.ink, true).setAccessibilityHeading(true);
        a.text(card, (a.demo ? "Offline sample" : "Saved ASIC readings") + " · " + HistoryPanel.WINDOWS[window], 14, a.quiet, false);
        if (cached.asics == 0) {
            a.text(card, "No ASIC miners. CPU hashrate is tracked separately.", 15, a.ink, false);
            return;
        }
        String metric = power ? "Power" : "Hashrate", key = power ? "watts" : "rate";
        a.action(card, "Time window: " + HistoryPanel.WINDOWS[window], false, () -> new AlertDialog.Builder(a).setTitle("Time window")
            .setSingleChoiceItems(HistoryPanel.WINDOWS, window, (d, i) -> {
                window = i; cached = null; d.dismiss(); a.render();
            }).setNegativeButton("Cancel", null).show());
        a.action(card, "Metric: " + metric, false, () -> new AlertDialog.Builder(a).setTitle("Fleet metric")
            .setSingleChoiceItems(new String[]{"Hashrate", "Power"}, power ? 1 : 0, (d, i) -> {
                power = i == 1; d.dismiss(); a.render();
            }).setNegativeButton("Cancel", null).show());
        HistorySeries series = new HistorySeries(cached.points, key, cached.start, cached.end);
        int buckets = cached.points.length();
        if (series.count > 0) {
            Spark chart = new Spark(a, series.points, key, cached.start, cached.end);
            String summary = series.count + " of " + buckets + " buckets with all ASICs reporting. Latest total: " + value(series.latest);
            chart.setContentDescription(metric + " trend. " + HistoryPanel.WINDOWS[window] + ". " + summary + ". Minimum " + value(series.low) + ", maximum " + value(series.high));
            card.addView(chart, -1, a.dp(a.narrow ? 76 : 100));
            a.text(card, summary, 15, a.ink, false);
        } else a.text(card, "No complete fleet readings for this metric in " + HistoryPanel.WINDOWS[window].toLowerCase(java.util.Locale.ROOT) + ".", 15, a.quiet, false);
        a.text(card, a.demo && power ? "The demo supplies one power snapshot, not a power history."
            : "Latest readings per bucket must cover every ASIC within 30 seconds. Gaps are blank.", 13, a.quiet, false);
        a.pair(card, "Best reported ASIC share", FleetOverviewOrder.best(fleet));
    }

    private String value(double n) {
        if (n > 0 && n < 0.1) return String.format(java.util.Locale.US, "%.3g", n) + (power ? " W" : " GH/s");
        return Journal.trim(n) + (power ? " W" : " GH/s");
    }
}
