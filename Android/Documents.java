package app.hashfleet.preview;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.Intent;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Typeface;
import android.graphics.pdf.PdfDocument;
import android.net.Uri;
import android.widget.LinearLayout;
import android.widget.ScrollView;

import org.json.JSONArray;
import org.json.JSONException;
import org.json.JSONObject;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.math.BigDecimal;
import java.nio.charset.StandardCharsets;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.Date;
import java.util.HashSet;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.TimeZone;

/**
 * Anonymous on-demand reports and address-only fleet backup.
 * Reports use Miner N labels and never include names, addresses, wallets or credentials.
 * Backups reuse the desktop document: version 1 with address and name only.
 * Android storage remains private IPv4 host or host:port, capped at 16.
 */
final class Documents {
    static final int CREATE_CSV = 4101;
    static final int CREATE_PDF = 4102;
    static final int CREATE_BACKUP = 4103;
    static final int OPEN_BACKUP = 4104;

    private static final int MAX_FILE = 256 * 1024;
    private static final int MAX_ENTRIES = 128;
    private static final int ANDROID_CAP = 16;
    private static final int MAX_NAME = 64;
    private static final int MAX_ADDRESS = 512;
    private static final long STALE_MS = 120_000L;
    private static final long SKEW_MS = 60_000L;

    private static final String SCOPE =
        "On-demand snapshot, not a daily report. No history, energy consumption or electricity costs are inferred.";
    private static final String PRIVACY =
        "Anonymous miner labels. Names, IP addresses, hostnames, wallets, pool details and credentials are excluded.";
    private static final String FRESHNESS =
        "Fresh means observed within 120 seconds of capture. "
            + "Connection status is from the last check, not a new connection test. "
            + "Cached, stale, offline and unconfirmed readings are excluded from subtotals. "
            + "Power uses its own observation time: missing, future or over-120-second observations "
            + "are omitted as Not reported.";
    private static final String MISSING =
        "Not reported means missing, invalid or no longer current, never an assumed zero.";
    private static final String BACKUP_PRIVACY =
        "Backups include private local miner addresses and names. They exclude credentials, wallet values, "
            + "telemetry, and miner settings. Share the file with people you trust.";

    private static byte[] pendingBytes;
    private static String pendingTitle;
    private static List<Entry> pendingSource;
    private static List<Entry> pendingAdditions;
    private static List<Entry> pendingAlready;
    private static String pendingFingerprint;

    private Documents() {}

    static void reports(MainActivity activity) {
        if (!usable(activity)) return;
        Snapshot report = capture(activity);
        LinearLayout page = activity.column();
        page.setPadding(activity.dp(2), activity.dp(2), activity.dp(2), activity.dp(6));
        title(activity, page, "Fleet snapshot");
        note(activity, page, report.demo ? "DEMO / SIMULATED READINGS" : "Miner-reported readings", true);
        note(activity, page, "Captured: " + stamp(report.capturedAt), false);
        note(activity, page, SCOPE, false);
        note(activity, page, "ASIC report only. XMRig CPU entries are excluded.", false);
        note(activity, page, PRIVACY, false);
        note(activity, page, connections(report), false);
        note(activity, page, freshnessLine(report), false);
        note(activity, page, "Hashrate subtotal: " + hashrateText(report.hashrate.value)
            + " (" + coverage(report.hashrate) + ")", true);
        note(activity, page, "Power subtotal: " + metric(report.power.value, "W")
            + " (" + coverage(report.power) + ")", true);
        note(activity, page, MISSING, false);
        if (report.miners.isEmpty()) note(activity, page, "No miners in this fleet.", false);
        int shown = Math.min(report.miners.size(), 6);
        for (int i = 0; i < shown; i++) minerCard(activity, page, report.miners.get(i));
        if (report.miners.size() > shown) {
            note(activity, page, (report.miners.size() - shown) + " more miners are in the full CSV and PDF.", false);
        }
        ScrollView scroll = new ScrollView(activity);
        scroll.addView(page);
        new AlertDialog.Builder(activity)
            .setTitle("Anonymous report")
            .setView(scroll)
            .setNegativeButton("Close", null)
            .setNeutralButton("Save CSV", (dialog, which) -> offer(activity, CREATE_CSV, "text/csv",
                "hash-fleet-snapshot.csv", csv(report)))
            .setPositiveButton("Save PDF", (dialog, which) -> offer(activity, CREATE_PDF, "application/pdf",
                "hash-fleet-snapshot.pdf", pdf(report)))
            .show();
    }

    static void backup(MainActivity activity) {
        if (!usable(activity)) return;
        LinearLayout page = activity.column();
        page.setPadding(activity.dp(2), activity.dp(2), activity.dp(2), activity.dp(4));
        title(activity, page, activity.demo ? "Demo fleet" : hosts(activity).size() + " saved addresses");
        note(activity, page, BACKUP_PRIVACY, false);
        note(activity, page, "Desktop backups omit XMRig CPU entries. Add those separately.", false);
        note(activity, page, "Restore only adds addresses that are not already saved. Names and existing miners stay as they are.", false);
        if (activity.demo) note(activity, page, "Demo mode cannot export a backup. Adding miners leaves the demo.", false);
        new AlertDialog.Builder(activity)
            .setTitle("Fleet backup")
            .setView(page)
            .setNegativeButton("Close", null)
            .setNeutralButton("Restore", (dialog, which) -> pickBackup(activity))
            .setPositiveButton("Export", (dialog, which) -> exportBackup(activity))
            .show();
    }

    static void result(MainActivity activity, int request, int resultCode, Intent data) {
        if (!usable(activity)) return;
        try {
            boolean accepted = resultCode == Activity.RESULT_OK && data != null && data.getData() != null;
            if (!accepted) {
                clearPendingFile();
                if (request == OPEN_BACKUP) activity.toast("Restore cancelled. Nothing changed.");
                return;
            }
            Uri uri = data.getData();
            if (request == CREATE_CSV || request == CREATE_PDF || request == CREATE_BACKUP) writeChosen(activity, uri);
            else if (request == OPEN_BACKUP) review(activity, uri);
        } catch (RuntimeException failure) {
            clearPendingFile();
            activity.toast("The file could not be used. Nothing changed.");
        }
    }

    private static boolean usable(MainActivity activity) {
        return activity != null && !activity.isFinishing();
    }

    private static List<String> hosts(MainActivity activity) {
        return activity.hosts == null ? new ArrayList<String>() : activity.hosts;
    }

    private static void offer(MainActivity activity, int request, String mime, String filename, byte[] bytes) {
        if (bytes == null || bytes.length == 0 || bytes.length > MAX_FILE) {
            activity.toast("This file could not be prepared.");
            return;
        }
        pendingBytes = bytes;
        pendingTitle = filename;
        Intent intent = new Intent(Intent.ACTION_CREATE_DOCUMENT);
        intent.addCategory(Intent.CATEGORY_OPENABLE);
        intent.setType(mime);
        intent.putExtra(Intent.EXTRA_TITLE, filename);
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
        if (!launch(activity, intent, request)) {
            clearPendingFile();
            activity.toast("No document app is available.");
        }
    }

    private static void exportBackup(MainActivity activity) {
        if (activity.demo) {
            activity.toast("Demo mode cannot export a backup.");
            return;
        }
        try {
            offer(activity, CREATE_BACKUP, "application/json", "hash-fleet-backup.json", encode(activity));
        } catch (BackupException | JSONException failure) {
            activity.toast(failure.getMessage() == null
                ? "Saved addresses could not be exported. Nothing was written." : failure.getMessage());
        }
    }

    private static void pickBackup(MainActivity activity) {
        Intent intent = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        intent.addCategory(Intent.CATEGORY_OPENABLE);
        intent.setType("application/json");
        intent.putExtra(Intent.EXTRA_MIME_TYPES, new String[]{"application/json", "text/plain", "application/octet-stream"});
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
        if (!launch(activity, intent, OPEN_BACKUP)) activity.toast("No document app is available.");
    }

    private static boolean launch(MainActivity activity, Intent intent, int request) {
        try {
            if (intent.resolveActivity(activity.getPackageManager()) == null) return false;
            activity.startActivityForResult(intent, request);
            return true;
        } catch (RuntimeException failure) {
            return false;
        }
    }

    private static void writeChosen(MainActivity activity, Uri uri) {
        byte[] bytes = pendingBytes;
        String title = pendingTitle;
        clearPendingFile();
        if (bytes == null) {
            activity.toast("The export expired. Create it again.");
            return;
        }
        int mode = Intent.FLAG_GRANT_WRITE_URI_PERMISSION;
        try {
            activity.getContentResolver().takePersistableUriPermission(uri, mode);
        } catch (SecurityException ignored) {
            // Create-document grants are often temporary. The immediate write still uses that grant.
        }
        try (OutputStream out = activity.getContentResolver().openOutputStream(uri, "wt")) {
            if (out == null) throw new IOException("unavailable");
            out.write(bytes);
            out.flush();
        } catch (IOException | RuntimeException failure) {
            activity.toast("The file was not saved.");
            return;
        }
        activity.toast((title == null ? "File" : title) + " saved.");
    }

    private static void clearPendingFile() {
        pendingBytes = null;
        pendingTitle = null;
    }

    private static void clearPendingRestore() {
        pendingSource = null;
        pendingAdditions = null;
        pendingAlready = null;
        pendingFingerprint = null;
    }

    private static void review(MainActivity activity, Uri uri) {
        final byte[] bytes;
        try {
            bytes = readBounded(activity, uri);
        } catch (IOException failure) {
            activity.toast(failure.getMessage() == null ? "This backup file could not be read." : failure.getMessage());
            return;
        }
        final List<Entry> document;
        try {
            document = decode(bytes);
        } catch (BackupException failure) {
            activity.toast(failure.getMessage());
            return;
        }
        final Plan plan;
        try {
            plan = plan(document, saved(activity));
        } catch (BackupException failure) {
            activity.toast(failure.getMessage());
            return;
        }
        pendingSource = document;
        pendingAdditions = plan.additions;
        pendingAlready = plan.already;
        pendingFingerprint = fingerprint(activity);
        confirm(activity, plan);
    }

    private static void confirm(MainActivity activity, Plan plan) {
        LinearLayout page = activity.column();
        page.setPadding(activity.dp(2), activity.dp(2), activity.dp(2), activity.dp(6));
        title(activity, page, plan.additions.size() + " to add");
        note(activity, page, plan.already.size() + " already saved and left unchanged.", false);
        note(activity, page, "Only the address list changes. Existing names are not replaced.", false);
        int shown = Math.min(plan.additions.size(), 8);
        for (int i = 0; i < shown; i++) {
            Entry entry = plan.additions.get(i);
            note(activity, page, (i + 1) + ". " + (entry.name.isEmpty() ? "Unnamed miner" : entry.name), true);
        }
        if (plan.additions.size() > shown) {
            note(activity, page, (plan.additions.size() - shown) + " more addresses.", false);
        }
        if (plan.additions.isEmpty()) note(activity, page, "Nothing new to add. The fleet stays as it is.", false);
        else if (activity.demo) note(activity, page, "Confirming leaves the demo.", false);
        new AlertDialog.Builder(activity)
            .setTitle("Add from backup?")
            .setView(page)
            .setNegativeButton("Cancel", (dialog, which) -> {
                clearPendingRestore();
                activity.toast("Restore cancelled. Nothing changed.");
            })
            .setPositiveButton(plan.additions.isEmpty() ? "Done" : "Add addresses", (dialog, which) -> apply(activity))
            .show();
    }

    private static void apply(MainActivity activity) {
        List<Entry> source = pendingSource;
        List<Entry> expectedAdditions = pendingAdditions;
        List<Entry> expectedAlready = pendingAlready;
        String expectedFleet = pendingFingerprint;
        clearPendingRestore();
        if (source == null || expectedAdditions == null || expectedFleet == null) {
            activity.toast("Review the backup again before applying.");
            return;
        }
        if (!expectedFleet.equals(fingerprint(activity))) {
            activity.toast("The fleet changed after this preview. Review the backup again.");
            return;
        }
        final Plan fresh;
        try {
            fresh = plan(source, saved(activity));
        } catch (BackupException failure) {
            activity.toast(failure.getMessage());
            return;
        }
        if (!same(expectedAdditions, fresh.additions) || !same(expectedAlready, fresh.already)) {
            activity.toast("This restore preview is no longer current. Review it again.");
            return;
        }
        if (fresh.additions.isEmpty()) {
            activity.toast("No new addresses. Nothing changed.");
            return;
        }
        if (hosts(activity).size() + fresh.additions.size() > ANDROID_CAP) {
            activity.toast("This phone keeps 16 miners. Remove one before adding more.");
            return;
        }
        List<String> before = new ArrayList<>(hosts(activity));
        boolean wasDemo = activity.demo;
        Map<String, String> names = readNames(activity);
        try {
            for (Entry entry : fresh.additions) {
                if (hosts(activity).contains(entry.host)) throw new BackupException("A duplicate address was rejected.");
                hosts(activity).add(entry.host);
                if (!entry.name.isEmpty()) names.put(entry.host, entry.name);
            }
            if (!writeNames(activity, names)) throw new BackupException("Names could not be saved, so no changes were applied.");
            activity.changeFleet(false);
        } catch (RuntimeException | BackupException failure) {
            hosts(activity).clear();
            hosts(activity).addAll(before);
            activity.changeFleet(wasDemo);
            activity.toast("The backup could not be saved, so no changes were applied.");
            return;
        }
        activity.toast("Added " + fresh.additions.size() + (fresh.additions.size() == 1 ? " miner." : " miners."));
    }

    private static byte[] readBounded(MainActivity activity, Uri uri) throws IOException {
        try (InputStream in = activity.getContentResolver().openInputStream(uri)) {
            if (in == null) throw new IOException("This backup file could not be read.");
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] block = new byte[8192];
            int count;
            while ((count = in.read(block)) != -1) {
                if (out.size() + count > MAX_FILE) throw new IOException("This backup file is too large.");
                out.write(block, 0, count);
            }
            return out.toByteArray();
        } catch (SecurityException failure) {
            throw new IOException("This backup file could not be read.");
        }
    }

    private static byte[] encode(MainActivity activity) throws BackupException, JSONException {
        JSONArray entries = new JSONArray();
        HashSet<String> seen = new HashSet<>();
        List<String> saved = hosts(activity);
        for (int i = 0; i < saved.size(); i++) {
            if (activity.isCPU(i)) continue;
            Entry entry = entry(saved.get(i), label(activity, i), i, true);
            if (!seen.add(entry.address)) continue;
            JSONObject item = new JSONObject();
            item.put("address", entry.address);
            item.put("name", entry.name);
            entries.put(item);
        }
        if (entries.length() == 0) throw new BackupException("No AxeOS addresses to export.");
        if (entries.length() > MAX_ENTRIES) throw new BackupException("This backup contains too many miners (" + entries.length() + ").");
        JSONObject root = new JSONObject();
        root.put("version", 1);
        root.put("entries", entries);
        byte[] bytes = root.toString().getBytes(StandardCharsets.UTF_8);
        if (bytes.length > MAX_FILE) throw new BackupException("This backup file is too large.");
        return bytes;
    }

    private static List<Entry> decode(byte[] bytes) throws BackupException {
        if (bytes == null || bytes.length > MAX_FILE) throw new BackupException("This backup file is too large.");
        String text = new String(bytes, StandardCharsets.UTF_8);
        if (text.indexOf('\u0000') >= 0) throw new BackupException("This is not a valid Hash Fleet backup file.");
        final JSONObject root;
        try {
            root = new JSONObject(text);
        } catch (JSONException failure) {
            throw new BackupException("This is not a valid Hash Fleet backup file.");
        }
        if (!exactKeys(root, "version", "entries")) throw new BackupException("This is not a valid Hash Fleet backup file.");
        Object versionValue = root.opt("version");
        if (!(versionValue instanceof Number) || versionValue instanceof Boolean) {
            throw new BackupException("This is not a valid Hash Fleet backup file.");
        }
        int version = ((Number) versionValue).intValue();
        if (version != 1) throw new BackupException("This backup uses version " + version + ", which this app can't open.");
        JSONArray raw = root.optJSONArray("entries");
        if (raw == null) throw new BackupException("This is not a valid Hash Fleet backup file.");
        if (raw.length() > MAX_ENTRIES) throw new BackupException("This backup contains too many miners (" + raw.length() + ").");
        List<Entry> entries = new ArrayList<>();
        HashSet<String> seen = new HashSet<>();
        for (int i = 0; i < raw.length(); i++) {
            JSONObject item = raw.optJSONObject(i);
            if (item == null || !exactKeys(item, "address", "name")) {
                throw new BackupException("Backup entry " + (i + 1) + " is invalid: This is not a valid Hash Fleet backup file.");
            }
            try {
                Entry entry = entry(item.getString("address"), item.getString("name"), i, false);
                if (seen.add(entry.address)) entries.add(entry);
            } catch (BackupException failure) {
                throw new BackupException("Backup entry " + (i + 1) + " is invalid: " + failure.getMessage());
            } catch (JSONException failure) {
                throw new BackupException("Backup entry " + (i + 1) + " is invalid: This is not a valid Hash Fleet backup file.");
            }
        }
        return entries;
    }

    private static Plan plan(List<Entry> document, List<Entry> current) throws BackupException {
        if (current.size() > MAX_ENTRIES) {
            throw new BackupException("This backup contains too many miners (" + current.size() + ").");
        }
        HashSet<String> present = new HashSet<>();
        for (int i = 0; i < current.size(); i++) {
            Entry known = current.get(i);
            present.add(entry(known.address, known.name, i, true).address);
        }
        List<Entry> additions = new ArrayList<>();
        List<Entry> already = new ArrayList<>();
        for (Entry entry : document) {
            if (!present.add(entry.address)) already.add(entry);
            else additions.add(entry);
        }
        return new Plan(additions, already);
    }

    private static List<Entry> saved(MainActivity activity) {
        List<Entry> entries = new ArrayList<>();
        List<String> hosts = hosts(activity);
        for (int i = 0; i < hosts.size(); i++) entries.add(new Entry(hosts.get(i), hosts.get(i), label(activity, i)));
        return entries;
    }

    private static String label(MainActivity activity, int index) {
        try {
            String name = activity.nameAt(index);
            return name == null ? "" : name;
        } catch (RuntimeException failure) {
            return "";
        }
    }

    private static Entry entry(String address, String name, int index, boolean existing) throws BackupException {
        String clean = validatedName(name);
        String canonical = canonical(address);
        String host = androidHost(canonical);
        if (host == null) {
            throw invalid(existing, index, "A backup entry contains an unsupported or malformed miner address.");
        }
        return new Entry(canonical, host, clean);
    }

    private static String validatedName(String name) throws BackupException {
        String trimmed = name == null ? "" : name.trim();
        if (trimmed.length() > MAX_NAME || containsControl(trimmed)) {
            throw new BackupException("A backup entry contains an invalid miner name.");
        }
        return trimmed;
    }

    private static String canonical(String address) throws BackupException {
        String trimmed = address == null ? "" : address.trim();
        if (trimmed.isEmpty() || utf8Length(trimmed) > MAX_ADDRESS) badAddress();
        if (containsControl(trimmed) || trimmed.indexOf('\\') >= 0 || trimmed.indexOf('%') >= 0) badAddress();
        String candidate = trimmed.contains("://") ? trimmed : "http://" + trimmed;
        int schemeEnd = candidate.indexOf("://");
        if (schemeEnd <= 0) badAddress();
        String scheme = candidate.substring(0, schemeEnd).toLowerCase(Locale.US);
        if (!"http".equals(scheme) && !"https".equals(scheme)) badAddress();
        String rest = candidate.substring(schemeEnd + 3);
        if (rest.indexOf('@') >= 0 || rest.indexOf('?') >= 0 || rest.indexOf('#') >= 0) badAddress();
        int slash = rest.indexOf('/');
        String authority = slash < 0 ? rest : rest.substring(0, slash);
        String path = slash < 0 ? "" : rest.substring(slash);
        if (!(path.isEmpty() || "/".equals(path)) || authority.isEmpty() || authority.endsWith(":")) badAddress();
        String host;
        Integer port = null;
        if (authority.startsWith("[")) {
            int end = authority.indexOf(']');
            if (end < 2) badAddress();
            host = authority.substring(0, end + 1);
            String tail = authority.substring(end + 1);
            if (!tail.isEmpty()) {
                if (!tail.startsWith(":") || tail.length() == 1) badAddress();
                port = port(tail.substring(1));
            }
        } else {
            int colon = authority.lastIndexOf(':');
            if (colon >= 0 && authority.indexOf(':') == colon) {
                host = authority.substring(0, colon);
                port = port(authority.substring(colon + 1));
            } else host = authority;
        }
        if (!validHost(host)) badAddress();
        host = host.toLowerCase(Locale.US);
        if (("http".equals(scheme) && Integer.valueOf(80).equals(port))
            || ("https".equals(scheme) && Integer.valueOf(443).equals(port))) port = null;
        String canonical = scheme + "://" + host + (port == null ? "" : ":" + port);
        if (utf8Length(canonical) > MAX_ADDRESS) badAddress();
        return canonical;
    }

    private static Integer port(String text) throws BackupException {
        if (text.isEmpty() || text.length() > 5) badAddress();
        int value = 0;
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            if (c < '0' || c > '9') badAddress();
            value = value * 10 + (c - '0');
        }
        if (value < 1 || value > 65535) badAddress();
        return Integer.valueOf(value);
    }

    private static boolean validHost(String host) {
        if (host.startsWith("[") && host.endsWith("]")) return ipv6(host.substring(1, host.length() - 1));
        if (host.indexOf(':') >= 0 || utf8Length(host) > 253) return false;
        String normalized = host.endsWith(".") ? host.substring(0, host.length() - 1) : host;
        boolean digits = true;
        for (int i = 0; i < normalized.length() && digits; i++) {
            char c = normalized.charAt(i);
            digits = c == '.' || (c >= '0' && c <= '9');
        }
        if (digits) return ipv4(normalized);
        if (normalized.isEmpty()) return false;
        int start = 0;
        for (int i = 0; i <= normalized.length(); i++) {
            if (i != normalized.length() && normalized.charAt(i) != '.') continue;
            String label = normalized.substring(start, i);
            if (label.isEmpty() || utf8Length(label) > 63) return false;
            if (label.charAt(0) == '-' || label.charAt(label.length() - 1) == '-') return false;
            for (int c = 0; c < label.length(); c++) {
                char ch = label.charAt(c);
                boolean ok = (ch >= 'A' && ch <= 'Z') || (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch == '-';
                if (!ok) return false;
            }
            start = i + 1;
        }
        return true;
    }

    private static boolean ipv4(String host) {
        int dots = 0;
        int start = 0;
        for (int i = 0; i <= host.length(); i++) {
            if (i != host.length() && host.charAt(i) != '.') continue;
            dots++;
            String part = host.substring(start, i);
            if (part.isEmpty() || part.length() > 3 || (part.length() > 1 && part.charAt(0) == '0')) return false;
            int value = 0;
            for (int c = 0; c < part.length(); c++) {
                char ch = part.charAt(c);
                if (ch < '0' || ch > '9') return false;
                value = value * 10 + (ch - '0');
            }
            if (value > 255) return false;
            start = i + 1;
        }
        return dots == 4;
    }

    private static boolean ipv6(String host) {
        if (host.indexOf(':') < 0 || host.contains(":::")) return false;
        int marks = 0;
        for (int i = 0; i < host.length() - 1; i++) if (host.charAt(i) == ':' && host.charAt(i + 1) == ':') marks++;
        if (marks > 1) return false;
        if (marks == 0 && (host.startsWith(":") || host.endsWith(":"))) return false;
        List<String> parts = new ArrayList<>();
        int start = 0;
        for (int i = 0; i <= host.length(); i++) {
            if (i != host.length() && host.charAt(i) != ':') continue;
            if (i > start) parts.add(host.substring(start, i));
            start = i + 1;
        }
        int groups = 0;
        for (int i = 0; i < parts.size(); i++) {
            String part = parts.get(i);
            if (part.indexOf('.') >= 0) {
                if (i != parts.size() - 1 || host.endsWith(":") || !ipv4(part)) return false;
                groups += 2;
            } else {
                if (part.length() > 4) return false;
                for (int c = 0; c < part.length(); c++) {
                    char ch = part.charAt(c);
                    boolean hex = (ch >= '0' && ch <= '9') || (ch >= 'a' && ch <= 'f') || (ch >= 'A' && ch <= 'F');
                    if (!hex) return false;
                }
                groups++;
            }
        }
        return marks == 1 ? groups < 8 : groups == 8;
    }

    /** Android stores private IPv4 as host or host:port. Canonical http:// is removed, including port 80. */
    private static String androidHost(String canonical) {
        if (!canonical.startsWith("http://")) return null;
        String authority = canonical.substring("http://".length());
        if (authority.startsWith("[")) return null;
        int colon = authority.lastIndexOf(':');
        String host = colon < 0 ? authority : authority.substring(0, colon);
        if (!ipv4(host)) return null;
        int first = octet(host, 0);
        int second = octet(host, 1);
        boolean lan = first == 10 || (first == 172 && second >= 16 && second <= 31) || (first == 192 && second == 168);
        if (!lan) return null;
        return colon < 0 ? host : authority;
    }

    private static int octet(String host, int index) {
        int start = 0;
        int seen = 0;
        for (int i = 0; i <= host.length(); i++) {
            if (i != host.length() && host.charAt(i) != '.') continue;
            if (seen == index) return Integer.parseInt(host.substring(start, i));
            seen++;
            start = i + 1;
        }
        return -1;
    }

    private static boolean exactKeys(JSONObject object, String... allowed) {
        HashSet<String> expect = new HashSet<>(Arrays.asList(allowed));
        Iterator<String> keys = object.keys();
        int count = 0;
        while (keys.hasNext()) {
            if (!expect.contains(keys.next())) return false;
            count++;
        }
        return count == expect.size();
    }

    private static boolean containsControl(String text) {
        for (int i = 0; i < text.length(); i++) if (Character.isISOControl(text.charAt(i))) return true;
        return false;
    }

    private static int utf8Length(String text) {
        return text.getBytes(StandardCharsets.UTF_8).length;
    }

    private static void badAddress() throws BackupException {
        throw new BackupException("A backup entry contains an unsupported or malformed miner address.");
    }

    private static BackupException invalid(boolean existing, int index, String reason) {
        return new BackupException((existing ? "Saved miner " : "Backup entry ") + (index + 1) + " is invalid: " + reason);
    }

    private static String fingerprint(MainActivity activity) {
        StringBuilder out = new StringBuilder();
        out.append(activity.demo ? "demo\n" : "live\n");
        for (String host : hosts(activity)) out.append(host).append('\n');
        return out.toString();
    }

    private static boolean same(List<Entry> left, List<Entry> right) {
        if (left == null || right == null || left.size() != right.size()) return false;
        for (int i = 0; i < left.size(); i++) {
            Entry a = left.get(i);
            Entry b = right.get(i);
            if (!a.address.equals(b.address) || !a.host.equals(b.host) || !a.name.equals(b.name)) return false;
        }
        return true;
    }

    private static Map<String, String> readNames(MainActivity activity) {
        Map<String, String> names = new LinkedHashMap<>();
        if (activity.prefs == null) return names;
        try {
            for (String host : activity.hosts) names.put(host, validatedName(activity.prefs.getString("name:" + host, "")));
        } catch (BackupException failure) {
            return new LinkedHashMap<>();
        }
        return names;
    }

    private static boolean writeNames(MainActivity activity, Map<String, String> names) {
        if (activity.prefs == null) return false;
        android.content.SharedPreferences.Editor editor = activity.prefs.edit();
        for (Map.Entry<String, String> item : names.entrySet()) {
            if (!item.getValue().isEmpty()) editor.putString("name:" + item.getKey(), item.getValue());
        }
        return editor.commit();
    }

    private static Snapshot capture(MainActivity activity) {
        long now = System.currentTimeMillis();
        JSONArray readings = activity.readings();
        if (readings == null) readings = new JSONArray();
        int count = activity.demo ? readings.length() : hosts(activity).size();
        List<Miner> miners = new ArrayList<>();
        for (int i = 0; i < count; i++) {
            JSONObject item = i < readings.length() ? readings.optJSONObject(i) : null;
            if (activity.isCPU(i)) continue;
            miners.add(miner(miners.size() + 1, item == null ? new JSONObject() : item, now, activity.demo));
        }
        return new Snapshot(now, activity.demo, miners);
    }

    private static Miner miner(int id, JSONObject item, long now, boolean demo) {
        boolean cached = item.optBoolean("cached", false);
        boolean offline = item.optBoolean("offline", false);
        boolean hasReading = item.has("metrics") || item.has("rate") || item.has("hashrate");
        String connection;
        if (offline) connection = "Offline at last check";
        else if (!hasReading || cached) connection = "Connection unconfirmed";
        else connection = "Online at last response";
        Long observed = whole(item, "observed");
        if (demo) observed = now;
        String freshness = freshness(observed, now, cached);
        boolean current = "Online at last response".equals(connection) && "Fresh at capture".equals(freshness);
        Double hashrate = nonNegative(decimal(item, "rate"));
        if (hashrate == null) hashrate = nonNegative(decimal(item, "hashrate"));
        Long powerClock = whole(item, "powerObserved");
        if (demo) powerClock = now;
        boolean powerFresh = powerClock != null && now >= powerClock && now - powerClock <= STALE_MS;
        Double power = powerFresh ? nonNegative(decimal(item, "watts")) : null;
        if (power == null && powerFresh) power = nonNegative(decimal(item, "power"));
        Double temperature = sensor(decimal(item, "temp"));
        if (temperature == null) temperature = sensor(decimal(item, "vrTemp"));
        return new Miner(id, connection, freshness, observed, hashrate, power, temperature,
            nonNegative(decimal(item, "fan")), nonNegative(decimal(item, "uptime")), current);
    }

    private static String freshness(Long observed, long now, boolean cached) {
        if (cached) return "Cached, not live";
        if (observed == null) return "Observation time unknown";
        long age = now - observed;
        if (age < -SKEW_MS) return "Future timestamp, not trusted";
        return age > STALE_MS ? "Stale at capture" : "Fresh at capture";
    }

    private static Double decimal(JSONObject item, String key) {
        if (!item.has(key) || item.isNull(key)) return null;
        Object value = item.opt(key);
        if (!(value instanceof Number) || value instanceof Boolean) return null;
        double raw = ((Number) value).doubleValue();
        return Double.isFinite(raw) ? Double.valueOf(raw) : null;
    }

    private static Long whole(JSONObject item, String key) {
        Double value = decimal(item, key);
        if (value == null) return null;
        double raw = value.doubleValue();
        if (raw < 0 || raw > Long.MAX_VALUE) return null;
        return Long.valueOf((long) raw);
    }

    private static Double nonNegative(Double value) {
        return value != null && value.doubleValue() >= 0 ? value : null;
    }

    private static Double sensor(Double value) {
        return value != null && value.doubleValue() > 0 && value.doubleValue() <= 200 ? value : null;
    }

    private static byte[] csv(Snapshot report) {
        String[] headers = {
            "report_type", "captured_at_utc", "data_source", "fleet_miner_count",
            "online_last_response", "offline_last_check", "connection_unconfirmed",
            "fresh_online_count", "hashrate_subtotal_GHs", "hashrate_reporting_count",
            "power_subtotal_W", "power_reporting_count", "miner", "connection", "freshness",
            "observed_at_utc", "included_in_subtotals", "hashrate_GHs", "power_W",
            "temperature_C", "fan_RPM", "uptime_seconds", "scope", "privacy", "freshness_policy"
        };
        List<String> meta = new ArrayList<>();
        meta.add("On-demand fleet snapshot");
        meta.add(stamp(report.capturedAt));
        meta.add(report.demo ? "Demo / simulated" : "Miner-reported");
        meta.add(String.valueOf(report.miners.size()));
        meta.add(String.valueOf(count(report, "Online at last response")));
        meta.add(String.valueOf(count(report, "Offline at last check")));
        meta.add(String.valueOf(report.miners.size() - count(report, "Online at last response") - count(report, "Offline at last check")));
        meta.add(String.valueOf(current(report)));
        meta.add(plain(report.hashrate.value));
        meta.add(String.valueOf(report.hashrate.reporting));
        meta.add(plain(report.power.value));
        meta.add(String.valueOf(report.power.reporting));
        StringBuilder out = new StringBuilder();
        out.append(csvRow(Arrays.asList(headers)));
        if (report.miners.isEmpty()) {
            List<String> line = new ArrayList<>(meta);
            line.add("No miners");
            for (int i = 0; i < 9; i++) line.add("");
            line.add(SCOPE);
            line.add(PRIVACY);
            line.add(FRESHNESS);
            out.append(csvRow(line));
        } else {
            for (Miner miner : report.miners) {
                List<String> line = new ArrayList<>(meta);
                line.add("Miner " + miner.id);
                line.add(miner.connection);
                line.add(miner.freshness);
                line.add(miner.observed == null ? "Unknown" : stamp(miner.observed.longValue()));
                line.add(miner.current ? "Yes" : "No");
                line.add(plain(miner.hashrate));
                line.add(plain(miner.power));
                line.add(plain(miner.temperature));
                line.add(plain(miner.fan));
                line.add(plain(miner.uptime));
                line.add(SCOPE);
                line.add(PRIVACY);
                line.add(FRESHNESS);
                out.append(csvRow(line));
            }
        }
        return out.toString().getBytes(StandardCharsets.UTF_8);
    }

    private static String csvRow(List<String> cells) {
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < cells.size(); i++) {
            if (i > 0) out.append(',');
            out.append(csvCell(cells.get(i)));
        }
        return out.append("\r\n").toString();
    }

    private static String csvCell(String text) {
        String value = text == null ? "" : text;
        int index = 0;
        while (index < value.length() && value.charAt(index) <= ' ') index++;
        boolean formula = index < value.length() && "=+-@".indexOf(value.charAt(index)) >= 0;
        return "\"" + ((formula ? "'" : "") + value).replace("\"", "\"\"") + "\"";
    }

    private static byte[] pdf(Snapshot report) {
        List<String> lines = new ArrayList<>();
        lines.add("B Fleet snapshot report");
        lines.add(report.demo ? "B DEMO / SIMULATED READINGS" : "B Miner-reported readings");
        lines.add("Captured: " + stamp(report.capturedAt));
        lines.add(SCOPE);
        lines.add(PRIVACY);
        lines.add(FRESHNESS);
        lines.add("");
        lines.add(connections(report));
        lines.add(freshnessLine(report));
        lines.add("B Hashrate subtotal: " + hashrateText(report.hashrate.value) + " (" + coverage(report.hashrate) + ")");
        lines.add("B Power subtotal: " + metric(report.power.value, "W") + " (" + coverage(report.power) + ")");
        lines.add(MISSING + " Per-miner values below may be last-known readings.");
        if (report.miners.isEmpty()) {
            lines.add("");
            lines.add("No miners in this fleet. Add a miner and capture a new report when readings are available.");
        }
        for (Miner miner : report.miners) {
            lines.add("");
            lines.add("B Miner " + miner.id);
            lines.add(miner.connection + " \u00b7 " + miner.freshness);
            lines.add("Observed: " + (miner.observed == null ? "Unknown" : stamp(miner.observed.longValue())));
            lines.add(miner.current
                ? "Included in fresh-online subtotals where reported."
                : "Last-known / unconfirmed readings. Excluded from subtotals.");
            lines.add("Hashrate: " + hashrateText(miner.hashrate) + " \u00b7 Power: " + metric(miner.power, "W"));
            lines.add("Chip temperature: " + metric(miner.temperature, "\u00b0C") + " \u00b7 Fan: " + metric(miner.fan, "RPM"));
            lines.add("Uptime: " + metric(miner.uptime, "seconds"));
        }
        List<List<String>> pages = paginate(lines, 36);
        PdfDocument document = new PdfDocument();
        Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        paint.setColor(Color.BLACK);
        for (int pageIndex = 0; pageIndex < pages.size(); pageIndex++) {
            PdfDocument.Page page = document.startPage(new PdfDocument.PageInfo.Builder(612, 792, pageIndex + 1).create());
            Canvas canvas = page.getCanvas();
            paint.setTypeface(Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD));
            paint.setTextSize(11f);
            canvas.drawText("HASH FLEET  /  SNAPSHOT", 40, 36, paint);
            float y = 68;
            for (String line : pages.get(pageIndex)) {
                boolean bold = line.startsWith("B ");
                String text = bold ? line.substring(2) : line;
                paint.setTypeface(Typeface.create(Typeface.SANS_SERIF, bold ? Typeface.BOLD : Typeface.NORMAL));
                paint.setTextSize(bold && text.startsWith("Fleet snapshot") ? 16f : 10f);
                canvas.drawText(pdfText(text), 40, y, paint);
                y += 18;
            }
            paint.setTypeface(Typeface.create(Typeface.SANS_SERIF, Typeface.NORMAL));
            paint.setTextSize(9f);
            canvas.drawText(pdfText("Captured " + stamp(report.capturedAt) + "  |  Page " + (pageIndex + 1)), 40, 770, paint);
            document.finishPage(page);
        }
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        try {
            document.writeTo(out);
        } catch (IOException failure) {
            return new byte[0];
        } finally {
            document.close();
        }
        return out.toByteArray();
    }

    private static List<List<String>> paginate(List<String> lines, int rows) {
        List<List<String>> pages = new ArrayList<>();
        List<String> page = new ArrayList<>();
        for (String line : lines) {
            boolean bold = line.startsWith("B ");
            String text = pdfText(bold ? line.substring(2) : line);
            List<String> parts = new ArrayList<>();
            if (text.isEmpty()) parts.add("");
            for (int i = 0; i < text.length(); i += 90) parts.add(text.substring(i, Math.min(text.length(), i + 90)));
            for (String part : parts) {
                if (page.size() == rows) {
                    pages.add(page);
                    page = new ArrayList<>();
                }
                page.add(bold ? "B " + part : part);
            }
        }
        if (page.isEmpty()) page.add("");
        pages.add(page);
        return pages;
    }

    private static String pdfText(String text) {
        StringBuilder out = new StringBuilder();
        for (int i = 0; i < text.length(); i++) {
            char c = text.charAt(i);
            out.append(c == '\u00b7' || c == '\u00b0' || (c >= 32 && c <= 126) ? c : '?');
        }
        return out.toString();
    }

    private static String connections(Snapshot report) {
        int online = count(report, "Online at last response");
        int offline = count(report, "Offline at last check");
        return report.miners.size() + " miners \u00b7 " + online + " online at last response \u00b7 "
            + offline + " offline at last check \u00b7 " + (report.miners.size() - online - offline) + " unconfirmed";
    }

    private static String freshnessLine(Snapshot report) {
        int fresh = current(report);
        return fresh + " fresh online \u00b7 " + (report.miners.size() - fresh) + " readings not fresh";
    }

    private static int count(Snapshot report, String connection) {
        int total = 0;
        for (Miner miner : report.miners) if (connection.equals(miner.connection)) total++;
        return total;
    }

    private static int current(Snapshot report) {
        int total = 0;
        for (Miner miner : report.miners) if (miner.current) total++;
        return total;
    }

    private static Total total(List<Miner> miners, boolean hashrate) {
        int eligible = 0;
        int reporting = 0;
        double sum = 0;
        for (Miner miner : miners) {
            if (!miner.current) continue;
            eligible++;
            Double value = hashrate ? miner.hashrate : miner.power;
            if (value != null && Double.isFinite(value.doubleValue()) && value.doubleValue() >= 0) {
                reporting++;
                sum += value.doubleValue();
            }
        }
        return new Total(reporting == 0 || !Double.isFinite(sum) ? null : Double.valueOf(sum), reporting, eligible);
    }

    private static String coverage(Total total) {
        return total.reporting + " of " + total.eligible + " fresh online miners";
    }

    private static String plain(Double value) {
        if (value == null || !Double.isFinite(value.doubleValue()) || value.doubleValue() < 0) return "Not reported";
        String text = BigDecimal.valueOf(value.doubleValue()).stripTrailingZeros().toPlainString();
        return "-0".equals(text) ? "0" : text;
    }

    private static String metric(Double value, String unit) {
        return value == null ? "Not reported" : plain(value) + " " + unit;
    }

    private static String hashrateText(Double gh) {
        if (gh == null || !Double.isFinite(gh.doubleValue()) || gh.doubleValue() < 0) return "Not reported";
        double value = gh.doubleValue();
        if (value >= 1_000_000d) return String.format(Locale.US, "%.2f PH/s", value / 1_000_000d);
        if (value >= 1000d) return String.format(Locale.US, "%.2f TH/s", value / 1000d);
        return String.format(Locale.US, "%.2f GH/s", value);
    }

    private static String stamp(long millis) {
        SimpleDateFormat format = new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US);
        format.setTimeZone(TimeZone.getTimeZone("UTC"));
        return format.format(new Date(millis));
    }

    private static void title(MainActivity activity, LinearLayout parent, String value) {
        activity.text(parent, value, 20, activity.ink, true).setPadding(0, activity.dp(2), 0, activity.dp(6));
    }

    private static void note(MainActivity activity, LinearLayout parent, String value, boolean strong) {
        activity.text(parent, value, 14, strong ? activity.ink : activity.quiet, strong)
            .setPadding(0, activity.dp(2), 0, activity.dp(2));
    }

    private static void minerCard(MainActivity activity, LinearLayout parent, Miner miner) {
        LinearLayout card = activity.card();
        activity.text(card, "Miner " + miner.id, 16, activity.ink, true);
        activity.text(card, miner.connection + "  \u00b7  " + miner.freshness, 13, activity.quiet, false);
        activity.text(card, "Hashrate " + hashrateText(miner.hashrate) + "    Power " + metric(miner.power, "W"),
            14, activity.ink, false);
    }

    private static final class Snapshot {
        final long capturedAt;
        final boolean demo;
        final List<Miner> miners;
        final Total hashrate;
        final Total power;

        Snapshot(long capturedAt, boolean demo, List<Miner> miners) {
            this.capturedAt = capturedAt;
            this.demo = demo;
            this.miners = miners;
            this.hashrate = Documents.total(miners, true);
            this.power = Documents.total(miners, false);
        }
    }

    private static final class Miner {
        final int id;
        final String connection;
        final String freshness;
        final Long observed;
        final Double hashrate;
        final Double power;
        final Double temperature;
        final Double fan;
        final Double uptime;
        final boolean current;

        Miner(int id, String connection, String freshness, Long observed, Double hashrate, Double power,
              Double temperature, Double fan, Double uptime, boolean current) {
            this.id = id;
            this.connection = connection;
            this.freshness = freshness;
            this.observed = observed;
            this.hashrate = hashrate;
            this.power = power;
            this.temperature = temperature;
            this.fan = fan;
            this.uptime = uptime;
            this.current = current;
        }
    }

    private static final class Total {
        final Double value;
        final int reporting;
        final int eligible;

        Total(Double value, int reporting, int eligible) {
            this.value = value;
            this.reporting = reporting;
            this.eligible = eligible;
        }
    }

    private static final class Entry {
        final String address;
        final String host;
        final String name;

        Entry(String address, String host, String name) {
            this.address = address;
            this.host = host;
            this.name = name;
        }
    }

    private static final class Plan {
        final List<Entry> additions;
        final List<Entry> already;

        Plan(List<Entry> additions, List<Entry> already) {
            this.additions = additions;
            this.already = already;
        }
    }

    private static final class BackupException extends Exception {
        BackupException(String message) { super(message); }
    }
}
