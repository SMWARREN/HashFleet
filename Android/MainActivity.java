package app.hashfleet.preview;

import android.app.*;
import android.content.*;
import android.content.res.Configuration;
import android.graphics.*;
import android.graphics.drawable.GradientDrawable;
import android.os.*;
import android.view.*;
import android.widget.*;
import org.json.*;
import java.io.IOException;
import java.util.*;
import java.util.concurrent.*;
import java.text.DateFormat;

public final class MainActivity extends Activity {
    final Handler main = new Handler(Looper.getMainLooper());
    final ExecutorService workers = Executors.newFixedThreadPool(4);
    final List<Future<?>> requests = new ArrayList<>();
    final List<String> hosts = new ArrayList<>();
    final Map<String, JSONObject> latest = new HashMap<>();
    final Map<String, JSONArray> history = new HashMap<>();
    SharedPreferences prefs;
    JSONArray samples;
    ScrollView scroll;
    LinearLayout body;
    final FleetOverview dashboard = new FleetOverview();
    boolean demo, active, narrow;
    int selected = -1, generation, pending;
    int bg, ink, quiet, surface, accent, border;
    static final int GOLD = 0xffffb32b;

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        prefs = getSharedPreferences("local", MODE_PRIVATE);
        boolean dark = (getResources().getConfiguration().uiMode & Configuration.UI_MODE_NIGHT_MASK)
            == Configuration.UI_MODE_NIGHT_YES;
        String theme = prefs.getString("theme", "System");
        if (!theme.equals("System")) dark = theme.equals("Dark");
        if (dark) setTheme(android.R.style.Theme_Material_NoActionBar);
        bg = dark ? 0xff060e11 : 0xfff5f6f8;
        surface = dark ? 0xff121e22 : Color.WHITE;
        ink = dark ? 0xfff5f8fa : 0xff151c21;
        quiet = dark ? 0xffafbdc2 : 0xff546068;
        border = dark ? 0xff27363c : 0xffe1e5e8;
        accent = dark ? GOLD : 0xff884900;
        Configuration config = getResources().getConfiguration();
        narrow = config.screenWidthDp / config.fontScale < 345;
        try {
            JSONArray saved = new JSONArray(prefs.getString("hosts", "[]"));
            for (int i = 0; i < saved.length(); i++) hosts.add(saved.getString(i));
            samples = Fleet.demo();
        } catch (IOException | JSONException e) { throw new IllegalStateException("Fleet initialization failed", e); }
        demo = prefs.getBoolean("demo", hosts.isEmpty());
        if (state != null) dashboard.restore(state);
        if (state != null) selected = state.getInt("detail", -1);
        if (state != null) page = state.getString("page", "fleet");
        String shortcut = getIntent().getStringExtra("shortcut");
        if (state == null && ("Activity".equals(shortcut)||"Energy & efficiency".equals(shortcut)||"App settings".equals(shortcut))) page = shortcut;
        FleetWidget.shortcuts(this);
        scroll = new ScrollView(this);
        scroll.setBackgroundColor(bg);
        scroll.setOnApplyWindowInsetsListener((view, insets) -> {
            view.setPadding(insets.getSystemWindowInsetLeft(), insets.getSystemWindowInsetTop(),
                insets.getSystemWindowInsetRight(), insets.getSystemWindowInsetBottom());
            return insets;
        });
        body = column();
        body.setPadding(dp(18), dp(16), dp(18), dp(28));
        scroll.addView(body);
        setContentView(scroll);
        getWindow().getDecorView().setSystemUiVisibility(dark ? 0 : View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR
            | View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
    }

    @Override public void onStart() { super.onStart(); Checks.window.activityStarted(); active = true; latest.clear(); refresh(); }
    @Override public void onStop() { Checks.window.activityStopped(); lifecycle++; Discovery.stop(this); active = false; cancel(); super.onStop(); }
    @Override public void onDestroy() { workers.shutdownNow(); super.onDestroy(); }
    @Override public void onSaveInstanceState(Bundle b) { dashboard.save(b); b.putInt("detail", selected); b.putString("page",page); super.onSaveInstanceState(b); }
    @Override public void onBackPressed() {
        if (!page.equals("fleet")) showPage("fleet");
        else if (selected >= 0) open(-1); else super.onBackPressed();
    }
    void open(int index) { page = "fleet"; selected = index; scroll.scrollTo(0, 0); render(); }
    void cancel() {
        generation++;
        main.removeCallbacksAndMessages(null);
        for (Future<?> job : requests) job.cancel(true);
        requests.clear();
        pending = 0;
    }
    void changeFleet(boolean simulate) {
        page = "fleet";
        history.keySet().retainAll(hosts);
        Checks.disable(this);
        dashboard.reset();
        demo = simulate;
        selected = -1;
        prefs.edit().putString("hosts", new JSONArray(hosts).toString()).putBoolean("demo", demo).apply();
        latest.clear();
        scroll.scrollTo(0, 0);
        refresh();
    }
    void refresh() {
        cancel();
        if (!active) return;
        if (demo || hosts.isEmpty()) { FleetWidget.publish(this); render(); return; }
        int ticket = generation;
        pending = hosts.size();
        if (page.equals("fleet") || body.getChildCount() == 0) render();
        for (String host : hosts) requests.add(workers.submit(() -> {
            JSONObject reading;
            boolean cpu=prefs.getBoolean("cpu:"+host,false);
            try { reading = Fleet.read(host,cpu,null); }
            catch (IOException | JSONException failure) { reading = new JSONObject(); }
            if(cpu) try { reading.put("cpu",true); } catch(JSONException impossible){throw new AssertionError(impossible);}
            JSONObject result = reading;
            String time = DateFormat.getTimeInstance(DateFormat.MEDIUM).format(new Date());
            main.post(() -> {
                if (ticket != generation || !active) return;
                if (result.has("metrics")) {
                    try { result.put("time", time).put("observed", System.currentTimeMillis()).put("powerObserved", System.currentTimeMillis()); } catch (JSONException impossible) { throw new AssertionError(impossible); }
                }
                JSONArray series = history.computeIfAbsent(host, key -> new JSONArray());
                if (result.has("rate")) series.put(result.opt("rate")); else series.put(JSONObject.NULL);
                if (series.length() > 60) series.remove(0);
                latest.put(host, result);
                Journal.record(this, host, result);
                if (--pending == 0) {
                    FleetWidget.publish(this);
                    main.postDelayed(this::refresh, interval() * 1000L);
                }
                if (page.equals("fleet")) render();
            });
        }));
    }

    int dp(int size) { return Math.round(size * getResources().getDisplayMetrics().density); }
    LinearLayout column() {
        LinearLayout box = new LinearLayout(this);
        box.setOrientation(LinearLayout.VERTICAL);
        return box;
    }
    LinearLayout row(LinearLayout parent) {
        LinearLayout box = new LinearLayout(this);
        box.setGravity(Gravity.CENTER_VERTICAL);
        parent.addView(box, -1, -2);
        return box;
    }
    void flex(LinearLayout row, View item) { row.addView(item, new LinearLayout.LayoutParams(0, -2, 1)); }
    GradientDrawable rounded(int fill, int line) {
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(fill); shape.setCornerRadius(dp(20)); shape.setStroke(dp(1), line);
        return shape;
    }
    void highlight(LinearLayout panel) {
        GradientDrawable tint = rounded(surface, 0x66dd921b);
        tint.setColors(new int[]{surface, bg == 0xff060e11 ? 0xff312314 : 0xfffff5e5});
        tint.setOrientation(GradientDrawable.Orientation.LEFT_RIGHT);
        panel.setBackground(tint);
    }
    void heading(String title, String subtitle) {
        LinearLayout header = card();
        highlight(header);
        text(header, title, 28, ink, true).setAccessibilityHeading(true);
        text(header, subtitle, 15, quiet, false);
    }
    LinearLayout card() {
        LinearLayout panel = column();
        panel.setBackground(rounded(surface, border));
        panel.setPadding(dp(17), dp(14), dp(17), dp(14));
        LinearLayout.LayoutParams p = new LinearLayout.LayoutParams(-1, -2);
        p.topMargin = dp(11); body.addView(panel, p);
        return panel;
    }
    TextView text(LinearLayout parent, String value, int size, int color, boolean bold) {
        TextView t = new TextView(this);
        t.setText(value); t.setTextSize(size); t.setTextColor(color);
        if (bold) t.setTypeface(Typeface.create(Typeface.DEFAULT, size >= 20 ? 700 : 600, false));
        t.setPadding(0, dp(2), 0, dp(2)); parent.addView(t);
        return t;
    }
    void action(LinearLayout parent, String label, boolean primary, Runnable callback) {
        button(parent, label, primary, 0, callback);
    }
    void route(String label, int icon, Runnable callback) {
        button(body, label, false, icon, callback);
    }
    void button(LinearLayout parent, String label, boolean primary, int icon, Runnable callback) {
        Button button = new Button(this);
        button.setText(label); button.setAllCaps(false); button.setTextSize(15);
        button.setMinHeight(dp(48)); button.setPadding(dp(14), dp(6), dp(14), dp(6));
        boolean back = label.startsWith("‹");
        boolean row = parent == body && !primary && !back;
        if (row) {
            button.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
            button.setLetterSpacing(0);
            button.setTextSize(icon == 0 ? 15 : 17);
            button.setTypeface(Typeface.create(Typeface.DEFAULT, 600, false));
            button.setMinHeight(dp(56));
            if (icon != 0) {
                android.graphics.drawable.Drawable start = getDrawable(icon).mutate();
                android.graphics.drawable.Drawable end = getDrawable(R.drawable.route_next).mutate();
                start.setTint(accent);
                end.setTint(quiet);
                button.setCompoundDrawablePadding(dp(10));
                button.setCompoundDrawablesRelativeWithIntrinsicBounds(start, null, end, null);
            }
        }
        GradientDrawable shape = rounded(primary ? GOLD : surface, primary ? GOLD : border);
        if (!row) shape.setCornerRadius(dp(26));
        button.setBackground(new android.graphics.drawable.RippleDrawable(
            android.content.res.ColorStateList.valueOf(0x44cd8820), shape, null));
        button.setTextColor(primary ? 0xff251600 : ink);
        button.setOnClickListener(v -> callback.run());
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(parent == body && !back ? -1 : -2, -2);
        params.topMargin = parent == body ? dp(10) : 0;
        button.setStateListAnimator(null);
        button.setElevation(0);
        parent.addView(button, params);
    }
    void pair(LinearLayout parent, String label, String value) {
        LinearLayout line = narrow ? column() : row(parent);
        if (narrow) parent.addView(line, -1, -2);
        line.setPadding(0, dp(5), 0, dp(5));
        TextView key = text(line, label, 15, quiet, false);
        TextView reading = text(line, value, 15, ink, false);
        reading.setFontFeatureSettings("'tnum'");
        if (!narrow) {
            key.setLayoutParams(new LinearLayout.LayoutParams(0, -2, 1));
            reading.setLayoutParams(new LinearLayout.LayoutParams(0, -2, 1.15f));
            reading.setGravity(Gravity.END);
            reading.setPaddingRelative(dp(6), dp(2), 0, dp(2));
        }
    }
    @Override public void onRequestPermissionsResult(int request, String[] perms, int[] results) {
        super.onRequestPermissionsResult(request, perms, results);
        if (request == 41 && page.equals("Alerts")) render();
    }
    int step, lifecycle;
    boolean practiceDgb, checking;
    String page = "fleet";
    int interval() { return prefs.getInt("seconds", 30); }
    void toast(String message) { Toast.makeText(this, message, Toast.LENGTH_LONG).show(); }
    void showPage(String key) {
        page = key;
        scroll.scrollTo(0, 0);
        render();
    }
    boolean isCPU(int i) {
        return !demo && i >= 0 && i < hosts.size() && prefs.getBoolean("cpu:"+hosts.get(i),false);
    }
    String nameAt(int i) {
        if (demo) return samples.optJSONObject(i).optString("name");
        String host = hosts.get(i);
        String label=prefs.getString("name:" + host, host);
        return label.isEmpty()?host:label;
    }
    @Override protected void onActivityResult(int request, int result, Intent intent) {
        super.onActivityResult(request, result, intent);
        Documents.result(this, request, result, intent);
    }
    JSONArray readings() {
        if (demo) return samples;
        JSONArray all = new JSONArray();
        for (String host : hosts) all.put(latest.getOrDefault(host, new JSONObject()));
        return all;
    }
    void render() {
        int offset = scroll.getScrollY();
        body.removeAllViews();
        JSONArray fleet = readings();
        if (selected >= fleet.length()) selected = -1;
        try {
            if (!page.equals("fleet")) Pages.render(this);
            else if (selected < 0) overview(fleet); else detail(fleet.getJSONObject(selected));
        } catch (IOException | JSONException error) {
            text(body, "Could not display this reading. Refresh to try again.", 16, ink, true);
        }
        scroll.post(() -> scroll.scrollTo(0, offset));
    }
    void overview(JSONArray fleet) throws JSONException, IOException {
        LinearLayout top = row(body);
        ImageView icon = new ImageView(this); icon.setImageResource(R.drawable.icon);
        top.addView(icon, dp(32), dp(32));
        text(top, "  Hash Fleet", 18, ink, true);
        if (narrow) top = row(body);
        else flex(top, new View(this));
        action(top, "Menu", false, () -> Pages.menu(this));
        top.addView(new View(this),dp(6),dp(1));
        action(top, "+ Add", true, this::add);
        text(body, demo ? "Demo fleet" : "My fleet", 31, ink, true).setAccessibilityHeading(true);
        text(body, demo ? "Simulated readings  ·  Offline" : pending > 0 ? "Refreshing local readings…" :
            "Local  ·  Refreshes every " + interval() + " seconds", 14, accent, true);
        if (fleet.length() > 0) {
            JSONObject stats = Fleet.totals(fleet);
            LinearLayout hero = card();
            GradientDrawable tint = rounded(surface, 0x77dd921b);
            tint.setColors(new int[]{surface, bg == 0xff060e11 ? 0xff312314 : 0xfffff1db});
            tint.setOrientation(GradientDrawable.Orientation.LEFT_RIGHT); hero.setBackground(tint);
            LinearLayout line = row(hero), values = column(); flex(line, values);
            text(values, demo ? "Sample fleet hashrate" : "ASIC hashrate", 14, accent, true);
            text(values, stats.getString("rate"), 31, ink, true);
            if (!narrow) {
                ImageView fans = new ImageView(this); fans.setImageResource(R.drawable.fans);
                line.addView(fans, dp(92), dp(65));
            }
            pair(hero, "Power", stats.getString("power"));
            pair(hero, "Efficiency", stats.getString("efficiency"));
            if (!demo) text(hero, stats.getString("coverage"), 13, quiet, false);
            List<Integer> visible = dashboard.minerHeader(this, fleet);
            for (int i : visible) {
                JSONObject item = fleet.getJSONObject(i), m = item.optJSONObject("metrics");
                String name = demo ? item.getString("name") : hosts.get(i);
                LinearLayout box = card(), heading = row(box), left = column(); flex(heading, left);
                text(left, nameAt(i), 17, ink, true);
                if (m == null) text(left, latest.containsKey(name) ? "Unavailable · Check address and Wi-Fi" : "Connecting…", 14, quiet, false);
                else {
                    if (item.optBoolean("cpu")) text(left,"XMRig  ·  "+m.getString("Hashrate"),15,quiet,false);
                    else text(left, m.getString("Hashrate") + "    ·    " + m.getString("Power") + "    ·    " + m.getString("ASIC"), 15, quiet, false);
                    if (!demo && !prefs.getBoolean("compact", false)) text(left, "Read at " + item.optString("time"), 13, accent, false);
                }
                text(heading, "›", 26, accent, true).setImportantForAccessibility(View.IMPORTANT_FOR_ACCESSIBILITY_NO);
                int index = i;
                box.setFocusable(true); box.setOnClickListener(v -> open(index));
            }
        } else {
            text(card(), "Add a miner on your Wi-Fi network or explore the offline demo.", 17, ink, false);
        }
        if (!demo && !hosts.isEmpty()) action(body, "Refresh now", true, this::refresh);
        action(body, demo ? "Exit demo" : "Explore demo", false, () -> changeFleet(!demo));
        if (fleet.length() != 0) dashboard.trend(this, fleet);
        if (!prefs.getBoolean("simple", false)) Pages.quickLinks(this);
        TextView footer = text(body, "Hash Fleet for Android  ·  " + Pages.version(this), 13, quiet, false);
        footer.setGravity(Gravity.CENTER); footer.setPadding(0, dp(12), 0, 0);
    }
    // Keep the formatted reading intact for TalkBack and localized separators.
    private void metric(LinearLayout parent, String value, int size) {
        int split = value.lastIndexOf(' ');
        if (split < 1 || !Character.isDigit(value.charAt(0))) {
            text(parent, value, 15, ink, false);
            return;
        }
        android.text.SpannableString styled = new android.text.SpannableString(value);
        int flags = android.text.Spanned.SPAN_EXCLUSIVE_EXCLUSIVE;
        styled.setSpan(new android.text.style.TypefaceSpan(Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)), 0, split, flags);
        styled.setSpan(new android.text.style.RelativeSizeSpan(size / 15f), 0, split, flags);
        styled.setSpan(new android.text.style.ForegroundColorSpan(quiet), split, value.length(), flags);
        TextView reading = text(parent, value, 15, ink, false);
        reading.setText(styled);
    }
    void sensorTile(LinearLayout parent, String title, String value, boolean first) {
        LinearLayout panel = narrow ? card() : column();
        if (!narrow) {
            panel.setBackground(rounded(surface, border));
            panel.setPadding(dp(14), dp(12), dp(14), dp(12));
            LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(0, -1, 1);
            if (!first) params.setMarginStart(dp(10));
            parent.addView(panel, params);
        }
        text(panel, title, 12, first ? accent : quiet, true);
        metric(panel, value, 22);
    }
    void detail(JSONObject item) throws JSONException {
        action(body, "‹  Overview", false, () -> open(-1));
        String name = demo ? item.getString("name") : hosts.get(selected);
        text(body, nameAt(selected), 28, ink, true).setAccessibilityHeading(true);
        JSONObject metrics = item.optJSONObject("metrics");
        if (metrics == null) text(body, pending > 0 ? "Connecting…" : "No current reading", 16, quiet, false);
        else {
            text(body, demo ? "Simulated readings" : "Read at " + item.optString("time"), 14, accent, true);
            LinearLayout hero = card();
            highlight(hero);
            LinearLayout line = row(hero), values = column();
            flex(line, values);
            text(values, demo ? "SAMPLE HASHRATE" : "LATEST HASHRATE", 12, accent, true)
                .setTypeface(Typeface.create(Typeface.MONOSPACE, 600, false));
            metric(values, metrics.getString("Hashrate"), 34);
            if (!isCPU(selected) && !narrow) {
                ImageView miner = new ImageView(this);
                miner.setImageResource(R.drawable.fans);
                line.addView(miner, dp(70), dp(54));
            }
            pair(hero, "Uptime", metrics.getString("Uptime"));
            pair(hero, "Accepted", metrics.getString("Accepted"));
            pair(hero, "Rejected", metrics.getString("Rejected"));
            if (!isCPU(selected)) {
                LinearLayout tiles = narrow ? body : row(body);
                if (!narrow) tiles.setPadding(0, dp(10), 0, 0);
                sensorTile(tiles, "Temperature", metrics.getString("ASIC"), true);
                sensorTile(tiles, "Power", metrics.getString("Power"), false);
            }
            JSONArray points = demo ? item.optJSONArray("trend") : history.get(name);
            if (points != null && points.length() >= 2) {
                LinearLayout chart = card();
                text(chart, "Hashrate trend", 17, ink, true).setAccessibilityHeading(true);
                chart.addView(new Trend(points), -1, dp(76));
                text(chart, demo ? "Sample trend  ·  Last 10 minutes" : "Recent readings  ·  This session", 13, quiet, false);
            }
            if (!isCPU(selected)) {
                LinearLayout sensors = card();
                text(sensors, "Device readings", 17, ink, true).setAccessibilityHeading(true);
                for (String key : new String[]{"Efficiency", "Regulator", "Fan", "Frequency", "Mining paused"})
                    pair(sensors, key, metrics.getString(key));
            } else {
                text(hero,"XMRig CPU  ·  Read only",14,quiet,false);
                pair(hero,"Mining paused",metrics.getString("Mining paused"));
            }
        }
        route("History", R.drawable.route_activity, () -> showPage("History"));
        if (!isCPU(selected)) route("Miner settings & diagnostics", R.drawable.route_diagnose, () -> showPage("Miner tools"));
        if (!demo) {
            action(body, "Refresh now", true, this::refresh);
            action(body, "Remove from fleet", false, () -> new AlertDialog.Builder(this)
                .setTitle("Remove " + name + "?").setMessage("This forgets the address and its saved readings on this phone.")
                .setNegativeButton("Cancel", null).setPositiveButton("Remove", (d, which) -> {
                    Journal.forget(this, name); prefs.edit().remove("name:" + name).remove("cpu:"+name).apply(); hosts.remove(name); history.remove(name); changeFleet(false);
                }).show());
        }
        Journal.activityStrip(this, selected);
    }
    final class Trend extends View {
        final JSONArray data;
        final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
        Trend(JSONArray points) {
            super(MainActivity.this); data = points;
            stroke.setColor(accent); stroke.setStrokeWidth(dp(2)); stroke.setStyle(Paint.Style.STROKE);
        }
        @Override protected void onDraw(Canvas canvas) {
            double high = 0, low = Double.MAX_VALUE;
            for (int i = 0; i < data.length(); i++) if (!data.isNull(i)) {
                high = Math.max(high, data.optDouble(i)); low = Math.min(low, data.optDouble(i));
            }
            Path path = new Path(); boolean start = true;
            for (int i = 0; i < data.length(); i++) {
                if (data.isNull(i)) { start = true; continue; }
                float x = (float) i * getWidth() / (data.length() - 1);
                float y = high == low ? getHeight() / 2f : dp(8) + (float)((high - data.optDouble(i)) / (high - low)) * (getHeight() - dp(16));
                if (start) path.moveTo(x, y); else path.lineTo(x, y);
                start = false;
            }
            canvas.drawPath(path, stroke);
        }
    }
    void add() {
        EditText address = new EditText(this);
        address.setHint("192.168.1.50"); address.setSingleLine(true);
        address.setInputType(android.text.InputType.TYPE_CLASS_TEXT | android.text.InputType.TYPE_TEXT_VARIATION_URI);
        LinearLayout form=column(); form.addView(address);
        CheckBox cpu=new CheckBox(this); cpu.setText("XMRig CPU · read-only /2/summary"); form.addView(cpu);
        AlertDialog dialog = new AlertDialog.Builder(this).setTitle("Add miner")
            .setMessage("Enter a private IPv4 address and optional port for AxeOS or XMRig. Use trusted Wi-Fi only. Readings use unencrypted HTTP. Adding exits the demo.")
            .setView(form).setNegativeButton("Cancel", null).setPositiveButton("Add", null).show();
        address.requestFocus();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            String host = address.getText().toString().trim();
            try { Fleet.endpoint(host); }
            catch (IOException e) { address.setError("Use a private IPv4 address, optionally with :port"); return; }
            if (host.endsWith(":80")) host = host.substring(0, host.length() - 3);
            if (hosts.contains(host)) { address.setError("Already in your fleet"); return; }
            if (hosts.size() >= 16) { address.setError("This preview supports 16 miners"); return; }
            prefs.edit().putBoolean("cpu:"+host,cpu.isChecked()).apply();
            hosts.add(host); dialog.dismiss(); changeFleet(false);
        });
    }
}
