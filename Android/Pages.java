package app.hashfleet.preview;

import android.app.AlertDialog;
import android.widget.*;
import org.json.*;
import java.io.*;
import java.nio.charset.StandardCharsets;

final class Pages {
    static String version(MainActivity a) {
        try {
            String version = a.getPackageManager().getPackageInfo(a.getPackageName(), 0).versionName;
            if (version != null && !version.isEmpty()) return version;
        } catch (android.content.pm.PackageManager.NameNotFoundException ignored) {
            // Package metadata is not available in every preview host.
        }
        return "Preview";
    }

    static final String[] routes = {"Manage miners", "Network insights", "Energy & efficiency", "Activity",
        "Achievements", "Reports & export", "Backup & restore", "App settings", "Alerts", "Guided demo", "About & support"};

    static void menu(MainActivity a) {
        new AlertDialog.Builder(a).setTitle("Hash Fleet").setItems(routes, (d, i) -> route(a, routes[i])).show();
    }
    static void route(MainActivity a, String key) {
        switch (key) {
            case "Reports & export": Documents.reports(a); break;
            case "Backup & restore": Documents.backup(a); break;
            case "Manage miners":
                if (a.demo) new AlertDialog.Builder(a).setTitle("Leave demo?")
                    .setMessage("Manage your saved miners instead of the simulated fleet. Saved addresses will refresh.")
                    .setNegativeButton("Cancel", null).setPositiveButton("Continue", (d, w) -> {
                        a.changeFleet(false); a.showPage("discovery");
                    }).show();
                else a.showPage("discovery"); break;
            default: a.showPage(key);
        }
    }
    static void quickLinks(MainActivity a) {
        a.text(a.body, "Analytics & tools", 20, a.ink, true).setPadding(0,a.dp(22),0,0);
        LinearLayout links = a.card();
        for (String key : routes) {
            LinearLayout line = a.row(links);
            line.setMinimumHeight(a.dp(49));
            a.text(line, key, 16, a.ink, false);
            a.flex(line, new android.view.View(a));
            a.text(line, "›", 22, a.accent, true);
            line.setOnClickListener(v -> route(a, key));
        }
    }
    static void render(MainActivity a) throws IOException, JSONException {
        a.action(a.body, a.selected >= 0 ? "‹  Miner" : "‹  Overview", false, () -> a.showPage("fleet"));
        switch (a.page) {
            case "discovery": if (!a.demo) Discovery.render(a); break;
            case "History": if (a.selected >= 0) Journal.history(a, a.selected); break;
            case "Miner tools": if (a.selected >= 0 && !a.isCPU(a.selected)) MinerTools.render(a, a.selected); break;
            case "Network insights": Insights.network(a); break;
            case "Energy & efficiency": Insights.energy(a); break;
            case "Achievements": Journal.achievements(a); break;
            case "Activity": Journal.activity(a); break;
            case "Alerts": Journal.alerts(a); break;
            case "App settings": settings(a); break;
            case "Guided demo": guide(a); break;
            case "About & support": about(a); break;
            default: a.open(-1);
        }
    }
    static void title(MainActivity a, String title, String subtitle) {
        a.heading(title, subtitle);
    }
    static void settings(MainActivity a) {
        title(a, "App settings", "Appearance and data on this phone");
        boolean simple = a.prefs.getBoolean("simple",false), compact = a.prefs.getBoolean("compact",false);
        a.action(a.body,"Dashboard: " + (simple ? "Essentials" : "Full View"),false,() -> {
            a.prefs.edit().putBoolean("simple",!simple).apply(); a.render();
        });
        a.text(a.card(),"Essentials keeps the overview compact. All tools are still available through Menu.",15,a.quiet,false);
        String[] modes = {"System", "Light", "Dark"};
        a.action(a.body,"Appearance: " + a.prefs.getString("theme","System"),false,() ->
            new AlertDialog.Builder(a).setTitle("Color mode").setItems(modes,(d,i) -> {
                a.prefs.edit().putString("theme",modes[i]).apply(); a.recreate();
            }).show());
        a.action(a.body,"Compact miner cards: " + (compact ? "On" : "Off"),false,() -> {
            a.prefs.edit().putBoolean("compact",!compact).apply(); a.render();
        });
        a.action(a.body,"Refresh interval: " + a.interval() + " seconds",false,() ->
            new AlertDialog.Builder(a).setTitle("While the app is open").setItems(new String[]{"15 seconds","30 seconds","60 seconds"},(d,i) -> {
                a.prefs.edit().putInt("seconds",15 << i).apply(); a.refresh(); a.render();
            }).show());
        Checks.controls(a);
        a.route("Alerts",R.drawable.route_controls,() -> a.showPage("Alerts"));
        a.route("Guided demo",R.drawable.route_controls,() -> a.showPage("Guided demo"));
        a.action(a.body,"Clear saved history",false,() -> new AlertDialog.Builder(a).setTitle("Clear history on this phone?")
            .setMessage("Removes saved samples, events and achievements. Miner settings and addresses are not changed.")
            .setNegativeButton("Cancel",null).setPositiveButton("Clear",(d,w) -> {
                for (String host : a.hosts) Journal.forget(a,host);
                a.history.clear(); a.toast("Saved history cleared");
            }).show());
    }
    static void guide(MainActivity a) throws IOException, JSONException {
        JSONArray lessons = new JSONArray(Fleet.swift(4,new byte[]{(byte)(a.prefs.getBoolean("simple",false)?1:0)}));
        if (a.step >= lessons.length()) a.step = 0;
        JSONObject step = lessons.getJSONObject(a.step), first = a.samples.getJSONObject(0);
        title(a, "Guided demo", "Sample data only  ·  Lesson " + (a.step+1) + " of " + lessons.length());
        LinearLayout card = a.card();
        a.text(card,step.getString("title"),22,a.ink,true);
        String id = step.getString("id");
        switch(id) {
            case "history": card.addView(a.new Trend(first.getJSONArray("trend")),-1,a.dp(90));
                a.text(card,"Open any miner and choose History to inspect readings over time.",16,a.quiet,false); break;
            case "openMiner": case "cooling": case "minerSettings": case "pools":
                a.text(card,first.getString("name"),18,a.accent,true);
                for (String key : new String[]{"Hashrate","ASIC","Fan"}) a.pair(card,key,first.getJSONObject("metrics").getString(key));
                a.text(card,"Open Miner settings & diagnostics to inspect cooling and pool configuration. No changes are sent in the demo.",15,a.quiet,false); break;
            case "chooseDGB": case "coinResult": case "openCoins":
                a.text(card,"Network insights uses the difficulty of the selected coin for solo odds. This does not change mining pools.",16,a.quiet,false);
                a.action(a.body,"Practice coin: " + (a.practiceDgb ? "DGB" : "BTC"),false,() -> { a.practiceDgb = !a.practiceDgb; a.render(); }); break;
            case "openEnergy": case "energy": a.pair(card,"Sample power","50.8 W"); a.pair(card,"At 0.15 USD/kWh","0.18 USD/day");
                a.text(card,"Energy & efficiency estimates costs from your rate and the power being reported.",16,a.quiet,false); break;
            case "openReports": case "previewReport": case "pdf":
                a.text(card,"Reports use anonymous labels. Preview a snapshot before choosing where to save a CSV or PDF.",16,a.quiet,false);
                for (int i = 0; i < a.samples.length(); i++) a.pair(card,"Miner " + (i+1),a.samples.getJSONObject(i).getJSONObject("metrics").getString("Hashrate")); break;
            case "alerts": case "openAlerts": a.text(card,"Open Alerts in the menu to set temperature and power thresholds or enable notifications. Demo readings never trigger notices.",16,a.quiet,false); break;
            case "appearance": case "openPreferences": case "dashboardView": a.text(card,"Menu → App settings lets you change between Essentials and Full View, set the color mode and choose a refresh interval.",16,a.quiet,false); break;
            default: a.pair(card,"Sample fleet",Fleet.totals(a.samples).getString("rate"));
                a.text(card,"Tap + Add to monitor a miner on your local network. Tap Menu for tools, reports and settings.",16,a.quiet,false);
        }
        a.action(a.body,a.step + 1 == lessons.length() ? "Done" : "Next",true,() -> {
            if (++a.step >= lessons.length()) { a.step=0; a.showPage("fleet"); } else a.showPage("Guided demo");
        });
        if (a.step>0) a.action(a.body,"Previous",false,() -> { a.step--; a.showPage("Guided demo"); });
    }
    static void about(MainActivity a) {
        title(a,"Hash Fleet", "Android " + version(a) + "  ·  Your hash. Your hardware.");
        a.text(a.card(),"For AxeOS miners, use a private IPv4 address on trusted Wi-Fi. If no reading appears, check the address, port, power and network isolation. Never forward a miner port to the internet.",16,a.ink,false);
        a.text(a.card(),"Addresses and saved telemetry stay on this device. HTTP readings are not encrypted. Public network data is requested only when you ask. Reports omit addresses. Backups include addresses and names.",16,a.ink,false);
        for (String file : new String[]{"HashFleet", "Swift", "AndroidNDK"}) a.action(a.body,file + " license",false,() -> {
            try (BufferedReader r = new BufferedReader(new InputStreamReader(a.getAssets().open(file+".txt"),StandardCharsets.UTF_8))) {
                StringBuilder s = new StringBuilder(); String line;
                while ((line=r.readLine())!=null) s.append(line).append('\n');
                new AlertDialog.Builder(a).setTitle(file).setMessage(s).setPositiveButton("Close",null).show();
            } catch(IOException e) { a.toast("Could not read the license"); }
        });
    }
}
