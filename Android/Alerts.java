package app.hashfleet.preview;

import android.Manifest;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.os.Build;
import android.widget.LinearLayout;
import java.util.ArrayList;
import java.util.List;
import org.json.JSONObject;

/** Foreground threshold alerts. Permission and saved switches are separate, and demo never notifies. */
public final class Alerts {
    static final String CHANNEL = "hashfleet.readings";
    static final int REQUEST = 41;

    private Alerts() {}

    public static void page(MainActivity activity) {
        if (activity == null) return;
        Journal.Store store = Journal.Store.load(activity);
        activity.text(activity.body, "Alerts", 28, activity.ink, true);
        activity.text(activity.body, permissionText(activity), 14, activity.accent, true);
        LinearLayout card = activity.card();
        activity.text(card, "Saved on this phone", 16, activity.ink, true);
        activity.pair(card, "Temperature", store.temperature ? "On at " + Journal.trim(store.tempThreshold) + " C" : "Off");
        activity.pair(card, "Power", store.power ? "On at " + Journal.trim(store.powerThreshold) + " W" : "Off");
        activity.pair(card, "Offline", store.offline ? "On" : "Off");
        activity.pair(card, "Best share and blocks", store.achievementsOn ? "On" : "Off");
        activity.text(card, "The first reading sets a baseline. A repeat waits 30 minutes. Demo readings never notify.", 13, activity.quiet, false);
        if (Build.VERSION.SDK_INT >= 33 && !allowed(activity)) {
            activity.action(activity.body, "Allow notifications", true, new Runnable() {
                public void run() {
                    activity.requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, REQUEST);
                }
            });
        }
        activity.action(activity.body, store.temperature ? "Turn temperature off" : "Turn temperature on", false,
            new Toggle(activity, "temperature"));
        activity.action(activity.body, "Chip threshold " + Journal.trim(store.tempThreshold) + " C", false,
            new Threshold(activity, true));
        activity.action(activity.body, store.power ? "Turn power off" : "Turn power on", false,
            new Toggle(activity, "power"));
        activity.action(activity.body, "Power threshold " + Journal.trim(store.powerThreshold) + " W", false,
            new Threshold(activity, false));
        activity.action(activity.body, store.offline ? "Turn offline off" : "Turn offline on", false,
            new Toggle(activity, "offline"));
        activity.action(activity.body, store.achievementsOn ? "Turn records off" : "Turn records on", false,
            new Toggle(activity, "achievements"));
        activity.text(activity.card(), "Enable background checks in App settings for periodic notices outside the app. Android may delay delivery.", 14, activity.ink, false);
    }

    static void deliver(android.content.Context activity, Journal.Store store, String host, long now) {
        if (activity.getSharedPreferences("local",0).getBoolean("demo",true) || !allowed(activity)) return;
        List<JSONObject> fresh = new ArrayList<>();
        for (JSONObject row : store.activity) {
            if (!host.equals(row.optString("host")) || row.optLong("observed") != now) continue;
            String kind = row.optString("kind");
            if ("temperature".equals(kind) && store.temperature) fresh.add(row);
            else if ("power".equals(kind) && store.power) fresh.add(row);
            else if ("power_normal".equals(kind) && store.power) fresh.add(row);
            else if (("offline".equals(kind) || "online".equals(kind)) && store.offline) fresh.add(row);
            else if (("best_share".equals(kind) || "block_found".equals(kind)) && store.achievementsOn) fresh.add(row);
        }
        if (fresh.isEmpty()) return;
        NotificationManager manager = activity.getSystemService(NotificationManager.class);
        if (manager == null) return;
        if (Build.VERSION.SDK_INT >= 26 && manager.getNotificationChannel(CHANNEL) == null) {
            NotificationChannel channel = new NotificationChannel(CHANNEL, "Miner readings", NotificationManager.IMPORTANCE_DEFAULT);
            channel.setDescription("Temperature, power, offline and record notices while Hash Fleet is open.");
            manager.createNotificationChannel(channel);
        }
        for (int i = 0; i < fresh.size() && i < 3; i++) notify(activity, manager, host, fresh.get(i), i);
    }

    private static void notify(android.content.Context activity, NotificationManager manager, String host, JSONObject row, int slot) {
        int id = (host + ":" + row.optString("kind")).hashCode();
        android.app.Notification.Builder builder = new android.app.Notification.Builder(activity, CHANNEL);
        Intent open = new Intent(activity, MainActivity.class);
        PendingIntent pending = PendingIntent.getActivity(activity, id, open, PendingIntent.FLAG_UPDATE_CURRENT | immutable());
        builder.setSmallIcon(android.R.drawable.stat_notify_sync)
            .setContentTitle(title(row.optString("kind"), host))
            .setContentText(row.optString("detail"))
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setContentIntent(pending);
        manager.notify(CHANNEL, id + slot, builder.build());
    }

    private static String title(String kind, String host) {
        if ("temperature".equals(kind)) return "Temperature on " + host;
        if ("power".equals(kind)) return "High power on " + host;
        if ("power_normal".equals(kind)) return "Power normal on " + host;
        if ("offline".equals(kind)) return "No reading from " + host;
        if ("online".equals(kind)) return "Reading resumed on " + host;
        if ("best_share".equals(kind)) return "Best share on " + host;
        if ("block_found".equals(kind)) return "Block counter on " + host;
        return "Hash Fleet";
    }

    private static final class Toggle implements Runnable {
        private final MainActivity activity;
        private final String key;
        Toggle(MainActivity activity, String key) { this.activity = activity; this.key = key; }
        public void run() { toggle(activity, key); }
    }

    private static final class Threshold implements Runnable {
        private final MainActivity activity;
        private final boolean temperature;
        Threshold(MainActivity activity, boolean temperature) { this.activity = activity; this.temperature = temperature; }
        public void run() { threshold(activity, temperature); }
    }

    private static void toggle(MainActivity activity, String key) {
        Journal.Store store = Journal.Store.load(activity);
        if ("temperature".equals(key)) store.temperature = !store.temperature;
        else if ("power".equals(key)) store.power = !store.power;
        else if ("offline".equals(key)) store.offline = !store.offline;
        else store.achievementsOn = !store.achievementsOn;
        store.save(activity);
        activity.toast(storeLabel(store, key));
        activity.render();
    }

    private static String storeLabel(Journal.Store store, String key) {
        boolean on = "temperature".equals(key) ? store.temperature : "power".equals(key) ? store.power
            : "offline".equals(key) ? store.offline : store.achievementsOn;
        return (on ? "On: " : "Off: ") + key;
    }

    private static void threshold(MainActivity activity, boolean temperature) {
        Journal.Store store = Journal.Store.load(activity);
        double current = temperature ? store.tempThreshold : store.powerThreshold;
        double next = temperature ? (current >= 90 ? 60 : current + 5) : (current >= 400 ? 80 : current + 20);
        if (temperature) store.tempThreshold = next; else store.powerThreshold = next;
        store.save(activity);
        activity.toast((temperature ? "Chip alert " : "Power alert ") + Journal.trim(next) + (temperature ? " C" : " W"));
        activity.render();
    }

    private static boolean allowed(android.content.Context activity) {
        if (Build.VERSION.SDK_INT < 33) return true;
        return activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED;
    }

    private static String permissionText(MainActivity activity) {
        if (Build.VERSION.SDK_INT < 33) return "This Android version does not ask for notification permission.";
        return allowed(activity) ? "Notification permission allowed" : "Notification permission not allowed";
    }

    private static int immutable() {
        return Build.VERSION.SDK_INT >= 23 ? PendingIntent.FLAG_IMMUTABLE : 0;
    }
}
