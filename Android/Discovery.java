package app.hashfleet.preview;

import android.app.AlertDialog;
import android.content.Context;
import android.net.nsd.NsdManager;
import android.net.nsd.NsdServiceInfo;
import android.text.InputType;
import android.view.View;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.TextView;
import java.io.IOException;
import java.net.Inet4Address;
import java.net.InetAddress;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;
import java.util.WeakHashMap;

/** Local roster tools. Discovery uses user-started mDNS/NSD only, never address-range scans. */
final class Discovery {
    private Discovery() { }
    private static final java.util.Map<MainActivity, Session> sessions = new WeakHashMap<>();

    private static final class Session {
        final NsdManager manager;
        NsdManager.DiscoveryListener listener;
        AlertDialog dialog;
        volatile boolean started, stopped;
        Session(NsdManager manager) { this.manager = manager; }
    }

    static void stop(MainActivity a) {
        Session session;
        synchronized (sessions) { session = sessions.remove(a); }
        if (session == null) return;
        session.stopped = true;
        if (session.started && session.listener != null) {
            try { session.manager.stopServiceDiscovery(session.listener); }
            catch (IllegalArgumentException ignored) { }
            session.started = false;
        }
        if (session.dialog != null && session.dialog.isShowing()) session.dialog.dismiss();
    }

    static void render(MainActivity a) {
        a.text(a.body, "Manage miners", 28, a.ink, true).setAccessibilityHeading(true);
        a.text(a.body, "Addresses and labels stay on this device. Discovery only asks your local network for advertised HTTP services.", 14, a.quiet, false);
        a.action(a.body, "Add addresses", true, () -> bulkAdd(a));
        a.action(a.body, "Discover on local network", false, () -> discover(a));
        EditText search = new EditText(a);
        search.setSingleLine(true);
        search.setHint("Search address or label");
        search.setInputType(InputType.TYPE_CLASS_TEXT);
        LinearLayout searchCard = a.card();
        searchCard.addView(search, -1, -2);
        LinearLayout list = a.card();
        a.text(list, "Fleet order  ·  " + a.hosts.size() + "/16", 17, a.ink, true);
        drawList(a, list, "");
        search.addTextChangedListener(new android.text.TextWatcher() {
            public void beforeTextChanged(CharSequence s, int start, int count, int after) { }
            public void onTextChanged(CharSequence s, int start, int before, int count) {
                list.removeAllViews();
                a.text(list, "Fleet order  ·  " + a.hosts.size() + "/16", 17, a.ink, true);
                drawList(a, list, s.toString());
            }
            public void afterTextChanged(android.text.Editable e) { }
        });
        if (a.hosts.isEmpty()) a.text(list, "No saved miners yet. Add an address or explore the offline demo.", 15, a.quiet, false);
        a.action(a.body, "Done", false, () -> a.showPage("fleet"));
    }

    private static void drawList(MainActivity a, LinearLayout list, String query) {
        String needle = query.toLowerCase(Locale.ROOT).trim();
        boolean found = false;
        for (int i = 0; i < a.hosts.size(); i++) {
            String host = a.hosts.get(i), label = a.prefs.getString("name:" + host, "");
            String display = label.trim().isEmpty() ? host : label.trim();
            if (!host.toLowerCase(Locale.ROOT).contains(needle) && !display.toLowerCase(Locale.ROOT).contains(needle)) continue;
            found = true;
            LinearLayout row = a.row(list);
            LinearLayout info = a.column();
            row.addView(info, new LinearLayout.LayoutParams(0, -2, 1));
            TextView title = a.text(info, display, 16, a.ink, true);
            title.setContentDescription(display + ", " + host);
            if (!display.equals(host)) a.text(info, host, 13, a.quiet, false);
            LinearLayout buttons = a.row(list);
            // Keep controls beside the corresponding item without changing roster order.
            list.removeView(buttons);
            row.addView(buttons, -2, -2);
            final String address = host;
            final int index = i;
            a.action(buttons, "Rename", false, () -> rename(a, address));
            a.action(buttons, "↑", false, () -> move(a, index, -1));
            a.action(buttons, "↓", false, () -> move(a, index, 1));
            a.action(buttons, "Remove", false, () -> remove(a, Collections.singletonList(address)));
        }
        if (!found && !needle.isEmpty()) a.text(list, "No matching miners.", 14, a.quiet, false);
        if (!a.hosts.isEmpty()) a.action(list, "Select multiple to remove", false, () -> selectRemovals(a));
    }

    private static void rename(MainActivity a, String host) {
        EditText input = new EditText(a);
        input.setSingleLine(true);
        input.setFilters(new android.text.InputFilter[]{new android.text.InputFilter.LengthFilter(64)});
        input.setHint(host);
        input.setText(a.prefs.getString("name:" + host, ""));
        new AlertDialog.Builder(a).setTitle("Label miner").setMessage(host).setView(input)
            .setNegativeButton("Cancel", null).setPositiveButton("Save", (d, w) -> {
                String value = input.getText().toString().trim();
                a.prefs.edit().putString("name:" + host, value).apply();
                a.showPage("discovery");
            }).show();
    }

    private static void move(MainActivity a, int from, int delta) {
        int to = from + delta;
        if (from < 0 || to < 0 || to >= a.hosts.size()) return;
        Collections.swap(a.hosts, from, to);
        a.changeFleet(false);
        a.showPage("discovery");
    }

    private static void selectRemovals(MainActivity a) {
        String[] names = new String[a.hosts.size()];
        boolean[] selected = new boolean[a.hosts.size()];
        for (int i = 0; i < names.length; i++) {
            String host = a.hosts.get(i), label = a.prefs.getString("name:" + host, "").trim();
            names[i] = label.isEmpty() ? host : label + "  ·  " + host;
        }
        new AlertDialog.Builder(a).setTitle("Select miners to remove")
            .setMultiChoiceItems(names, selected, (dialog, which, checked) -> selected[which] = checked)
            .setNegativeButton("Cancel", null).setPositiveButton("Review removal", (d, w) -> {
                List<String> targets = new ArrayList<>();
                for (int i = 0; i < selected.length; i++) if (selected[i]) targets.add(a.hosts.get(i));
                if (!targets.isEmpty()) remove(a, targets);
            }).show();
    }

    private static void remove(MainActivity a, List<String> targets) {
        List<String> copy = new ArrayList<>(targets);
        new AlertDialog.Builder(a).setTitle("Remove " + copy.size() + " miner(s)?")
            .setMessage("This forgets these local roster entries and saved session history. It does not contact or change the miners.")
            .setNegativeButton("Cancel", null).setPositiveButton("Remove", (d, w) -> {
                for (String host : copy) {
                    a.hosts.remove(host);
                    a.prefs.edit().remove("name:" + host).remove("cpu:"+host).apply();
                    Journal.forget(a, host);
                }
                a.changeFleet(false);
                a.showPage("discovery");
            }).show();
    }

    private static void bulkAdd(MainActivity a) {
        EditText input = new EditText(a);
        input.setHint("192.168.1.50\n192.168.1.51:8080");
        input.setMinLines(4);
        input.setGravity(android.view.Gravity.TOP | android.view.Gravity.START);
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_MULTI_LINE | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        AlertDialog dialog = new AlertDialog.Builder(a).setTitle("Add miners")
            .setMessage("One private IPv4 address per line, with an optional port. Addresses are checked locally before any network request. Changes to the fleet are saved only after review.")
            .setView(input).setNegativeButton("Cancel", null).setPositiveButton("Review", null).show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v -> {
            List<String> proposed = new ArrayList<>();
            List<String> errors = new ArrayList<>();
            Set<String> unique = new HashSet<>(a.hosts);
            String[] lines = input.getText().toString().split("\\R");
            for (String raw : lines) {
                String host = raw.trim();
                if (host.isEmpty()) continue;
                if (host.endsWith(":80")) host = host.substring(0, host.length() - 3);
                try {
                    Fleet.endpoint(host);
                    if (!unique.add(host)) errors.add(host + " · duplicate");
                    else proposed.add(host);
                } catch (IOException invalid) { errors.add(raw.trim() + " · invalid private IPv4 address/port"); }
            }
            if (proposed.isEmpty()) { input.setError(errors.isEmpty() ? "Enter one or more addresses" : errors.get(0)); return; }
            if (a.hosts.size() + proposed.size() > 16) { input.setError("Fleet limit is 16; " + (16 - a.hosts.size()) + " slots remain"); return; }
            String summary = "Add " + proposed.size() + " address(es)?\n\n" + join(proposed) +
                (errors.isEmpty() ? "" : "\n\nSkipped:\n" + join(errors));
            new AlertDialog.Builder(a).setTitle("Review addresses").setMessage(summary)
                .setNegativeButton("Back", null).setPositiveButton("Add", (d, w) -> {
                    a.hosts.addAll(proposed);
                    dialog.dismiss();
                    a.changeFleet(false);
                    a.showPage("discovery");
                }).show();
        });
    }

    private static String join(List<String> values) {
        StringBuilder out = new StringBuilder();
        for (String value : values) { if (out.length() > 0) out.append('\n'); out.append(value); }
        return out.toString();
    }

    private static void discover(MainActivity a) {
        NsdManager manager = (NsdManager) a.getSystemService(Context.NSD_SERVICE);
        final AlertDialog dialog = new AlertDialog.Builder(a).setTitle("Local network discovery")
            .setMessage("Searching for advertised HTTP services on this Wi-Fi network. No address-range scan is performed.")
            .setNegativeButton("Stop", (d, w) -> { }).create();
        final Set<String> found = new HashSet<>();
        final Session session = new Session(manager);
        session.dialog = dialog;
        stop(a);
        synchronized (sessions) { sessions.put(a, session); }
        final NsdManager.DiscoveryListener[] slot = new NsdManager.DiscoveryListener[1];
        slot[0] = new NsdManager.DiscoveryListener() {
            public void onDiscoveryStarted(String type) {
                session.started = true;
                if (session.stopped) {
                    try { manager.stopServiceDiscovery(this); } catch (IllegalArgumentException ignored) { }
                    session.started = false;
                }
            }
            public void onServiceFound(NsdServiceInfo service) {
                if (session.stopped || !"_http._tcp.".equalsIgnoreCase(service.getServiceType())) return;
                try { manager.resolveService(service, new NsdManager.ResolveListener() {
                    public void onResolveFailed(NsdServiceInfo info, int error) { }
                    public void onServiceResolved(NsdServiceInfo info) {
                        InetAddress address = info.getHost();
                        if (session.stopped || !(address instanceof Inet4Address)) return;
                        String host = address.getHostAddress() + (info.getPort() == 80 ? "" : ":" + info.getPort());
                        try { Fleet.endpoint(host); } catch (IOException invalid) { return; }
                        if (session.stopped || !found.add(host)) return;
                        a.runOnUiThread(() -> {
                            if (session.stopped || !dialog.isShowing()) return;
                            dialog.setMessage("Found " + found.size() + " private IPv4 HTTP service(s).\n\n" + join(new ArrayList<>(found)) + "\n\nStop, then choose addresses to review and add.");
                            dialog.getButton(AlertDialog.BUTTON_POSITIVE).setVisibility(View.VISIBLE);
                        });
                    }
                }); } catch (IllegalArgumentException ignored) { }
            }
            public void onServiceLost(NsdServiceInfo service) { }
            public void onDiscoveryStopped(String type) { }
            public void onStartDiscoveryFailed(String type, int error) {
                session.started = false;
                session.stopped = true;
                a.runOnUiThread(() -> {
                    if (dialog.isShowing()) dialog.setMessage("Local network discovery failed to start. You can still add addresses manually.");
                });
            }
            public void onStopDiscoveryFailed(String type, int error) { session.started = false; }
        };
        session.listener = slot[0];
        dialog.setButton(AlertDialog.BUTTON_POSITIVE, "Review found", (d, w) -> {
            List<String> snapshot = new ArrayList<>(found);
            stop(a);
            reviewFound(a, snapshot);
        });
        dialog.setOnDismissListener(d -> stop(a));
        dialog.show();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setVisibility(View.GONE);
        try { manager.discoverServices("_http._tcp.", NsdManager.PROTOCOL_DNS_SD, slot[0]); }
        catch (RuntimeException failure) {
            session.stopped = true;
            dialog.setMessage("Local network discovery could not start. You can still add addresses manually.");
        }
    }

    private static void reviewFound(MainActivity a, List<String> found) {
        List<String> available = new ArrayList<>();
        for (String host : found) if (!a.hosts.contains(host)) available.add(host);
        if (available.isEmpty()) { a.toast("No new discovered addresses to add"); return; }
        String[] labels = available.toArray(new String[0]);
        boolean[] checked = new boolean[labels.length];
        new AlertDialog.Builder(a).setTitle("Review discovered addresses")
            .setMessage("Select addresses to save. Discovery does not test or change miners.")
            .setMultiChoiceItems(labels, checked, (d, which, on) -> checked[which] = on)
            .setNegativeButton("Cancel", null).setPositiveButton("Add selected", (d, w) -> {
                List<String> chosen = new ArrayList<>();
                for (int i = 0; i < checked.length; i++) if (checked[i]) chosen.add(labels[i]);
                if (a.hosts.size() + chosen.size() > 16) { a.toast("Fleet limit is 16 miners"); return; }
                if (!chosen.isEmpty()) { a.hosts.addAll(chosen); a.changeFleet(false); a.showPage("discovery"); }
            }).show();
    }
}
