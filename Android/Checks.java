package app.hashfleet.preview;

import android.app.AlertDialog;
import android.app.job.*;
import android.content.*;
import android.os.*;
import org.json.*;
import java.io.IOException;
import java.util.*;
import java.util.concurrent.atomic.AtomicReference;

/** A single, optional read-only job. Nothing is restored automatically after reboot. */
public final class Checks extends JobService {
    private static final int ID = 3412;
    private static final String TOKEN = "scheduled", PINS = "checkPins";
    static final CheckWindow window = new CheckWindow();
    private final Handler main = new Handler(Looper.getMainLooper());
    private final AtomicReference<Thread> worker = new AtomicReference<>();

    /** A check may only publish in the same uninterrupted background interval it started in. */
    static final class CheckWindow {
        private int visible;
        private Object interval = new Object();

        synchronized void activityStarted() {
            visible++;
            interval = null;
        }

        synchronized void activityStopped() {
            if (--visible == 0) interval = new Object();
        }

        synchronized Object current() {
            return interval;
        }
    }

    static void disable(MainActivity a) {
        a.prefs.edit().remove(TOKEN).remove(PINS).apply();
        a.getSystemService(JobScheduler.class).cancel(ID);
    }

    private static String identity(MainActivity a, String host) {
        JSONObject item = a.latest.get(host);
        if (item == null || a.demo || !a.hosts.contains(host) || a.prefs.getBoolean("cpu:" + host, false)) return "";
        long age = System.currentTimeMillis() - item.optLong("observed");
        return age >= 0 && age < 120000 ? item.optString("pin", "") : "";
    }

    static void controls(MainActivity a) {
        JobScheduler scheduler = a.getSystemService(JobScheduler.class);
        boolean enabled = a.prefs.contains(TOKEN) && scheduler.getPendingJob(ID) != null;
        a.text(a.card(), a.demo ? "Background checks are off in demo mode." :
            "Optional read-only checks on unmetered networks about every 15 minutes. Android can delay checks. Changing the roster, entering demo or restarting the phone turns them off.", 14, a.quiet, false);
        if (a.demo) return;
        a.action(a.body, enabled ? "Stop background checks" : "Set up background checks", false, () -> {
            if (enabled) { disable(a); a.render(); return; }
            Map<String,String> eligible = new LinkedHashMap<>();
            for (String host : a.hosts) {
                String id = identity(a, host);
                if (!id.isEmpty()) eligible.put(host, id);
            }
            if (eligible.isEmpty()) { a.toast("Refresh an AxeOS miner with a reported hardware address first."); return; }
            String[] hosts = eligible.keySet().toArray(new String[0]);
            boolean[] selected = new boolean[hosts.length];
            int epoch = a.lifecycle;
            new AlertDialog.Builder(a).setTitle("Check via HTTP on any unmetered network?")
                .setMultiChoiceItems(hosts, selected, (d,i,on) -> selected[i] = on)
                .setNegativeButton("Cancel", null).setPositiveButton("Enable", (d,w) -> {
                    if (!a.active || a.lifecycle != epoch || a.demo) return;
                    Map<String,String> pins = new LinkedHashMap<>();
                    for (int i=0; i<hosts.length; i++) if (selected[i]) {
                        String host = hosts[i];
                        if (!eligible.get(host).equals(identity(a,host))) { a.toast("Reading changed. Select miners again."); return; }
                        pins.put(host, eligible.get(host));
                    }
                    if (pins.isEmpty()) { a.toast("No miners selected. Checks remain off."); return; }
                    String token = UUID.randomUUID().toString();
                    PersistableBundle extras = new PersistableBundle();
                    extras.putString(TOKEN,token);
                    JobInfo job = new JobInfo.Builder(ID,new ComponentName(a,Checks.class))
                        .setExtras(extras).setRequiredNetworkType(JobInfo.NETWORK_TYPE_UNMETERED)
                        .setPeriodic(15 * 60000L).build();
                    a.prefs.edit().putString(TOKEN,token).putString(PINS,new JSONObject(pins).toString()).apply();
                    boolean ok;
                    try { ok = scheduler.schedule(job) == JobScheduler.RESULT_SUCCESS; }
                    catch (RuntimeException denied) { ok = false; }
                    if (!ok) { disable(a); a.toast("Android could not schedule checks."); }
                    a.render();
                }).show();
        });
    }

    private boolean authorized(SharedPreferences p, String token, Object interval, Thread owner) {
        return interval != null && interval == window.current() && worker.get() == owner && !owner.isInterrupted()
            && token.equals(p.getString(TOKEN,null)) && !p.getBoolean("demo",true);
    }

    @Override public boolean onStartJob(JobParameters job) {
        String token = job.getExtras().getString(TOKEN);
        Object interval = window.current();
        if (token == null || interval == null) return false;
        SharedPreferences p = getSharedPreferences("local",MODE_PRIVATE);
        Thread next = new Thread(() -> {
            Thread owner = Thread.currentThread();
            try {
                if (!authorized(p, token, interval, owner)) return;
                JSONObject pins = new JSONObject(p.getString(PINS,"{}"));
                JSONArray roster = new JSONArray(p.getString("hosts","[]"));
                for (int i=0; i<roster.length(); i++) {
                    String host = roster.getString(i), pin = pins.optString(host, "");
                    if (pin.isEmpty() || p.getBoolean("cpu:"+host,false)) continue;
                    if (!authorized(p, token, interval, owner)) return;
                    JSONObject reading;
                    try {
                        reading = Fleet.read(host,false,pin);
                        long now = System.currentTimeMillis();
                        reading.put("observed",now).put("powerObserved",now);
                    } catch (IOException | JSONException unavailable) { reading = new JSONObject(); }
                    JSONObject result = reading;
                    main.post(() -> {
                        if (authorized(p, token, interval, owner)) Journal.recordVerified(this,host,result);
                    });
                }
            } catch (JSONException invalidRoster) { /* Never probe a fallback address. */ }
            finally {
                main.post(() -> {
                    if (worker.compareAndSet(owner, null)) jobFinished(job, false);
                });
            }
        },"FleetCheck");
        if (!worker.compareAndSet(null, next)) return false;
        next.start();
        return true;
    }

    @Override public boolean onStopJob(JobParameters job) {
        Thread current = worker.getAndSet(null);
        if (current != null) current.interrupt();
        return false;
    }
}
