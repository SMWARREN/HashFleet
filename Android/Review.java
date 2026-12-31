package app.hashfleet.preview;

import android.app.AlertDialog;
import android.os.SystemClock;
import android.widget.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import org.json.*;

/** The only device write boundary. No intents, persistence, retries or redirects. */
final class Review {
    private final MainActivity owner;
    private final String host;
    private final int index, lifecycle;
    private final boolean pool;
    private final long opened = SystemClock.elapsedRealtime();
    private Settings before;
    private boolean used;

    private Review(MainActivity a, boolean pool) {
        owner=a; this.pool=pool; index=a.selected; host=a.hosts.get(index); lifecycle=a.lifecycle;
    }
    private boolean current() {
        return owner.active && owner.lifecycle==lifecycle && !owner.demo && !owner.isCPU(index) && owner.selected==index
            && owner.page.equals("Miner tools") && index<owner.hosts.size() && host.equals(owner.hosts.get(index))
            && SystemClock.elapsedRealtime()-opened < 120000;
    }
    static void start(MainActivity a, boolean pool) {
        if(a.demo || !a.active || a.checking || a.selected<0 || a.selected>=a.hosts.size() || a.isCPU(a.selected)) return;
        Review r=new Review(a,pool);
        JSONObject displayed = a.latest.get(r.host);
        String expected = displayed == null ? "" : displayed.optString("pin");
        if (expected.isEmpty()) { a.toast("Refresh this miner to verify its identity first."); return; }
        a.checking=true;
        a.workers.submit(()->{
            try {
                r.before=Settings.read(r.host, pool);
                if (!r.before.identity.startsWith(expected + "/")) throw new IOException();
                String warning=pool?Fleet.swift(10,new byte[0]):"Enables automatic fan control and sets the target temperature. Check cooling and hardware limits first.";
                a.runOnUiThread(()->{a.checking=false; if(r.current()) r.editor(warning);});
            } catch(Exception e) { a.runOnUiThread(()->{a.checking=false; if(r.current()) a.toast("No verified device identity or supported settings. Nothing sent.");}); }
        });
    }
    static final class Settings {
        private static final String AUTO_FAN = "autofanspeed";
        private static final String TARGET = "temptarget";
        private final String identity;
        private final JSONObject data;
        private final String state;

        private Settings(JSONObject data, String identity, String state) {
            this.identity = identity;
            this.data = data;
            this.state = state;
        }

        static Settings read(String host, boolean pool) throws IOException, JSONException {
            byte[] info = Fleet.get(Fleet.endpoint(host));
            Fleet.swift(1, info);
            JSONObject data = new JSONObject(new String(info, StandardCharsets.UTF_8));
            String mac = Fleet.swift(11, info);
            for (String alias : new String[]{"macAddress", "mac"}) {
                if (data.has(alias) && !mac.equalsIgnoreCase(data.getString(alias).replace(":", "").replace("-", ""))) {
                    throw new IOException();
                }
            }
            String board = data.getString("boardVersion"), version = data.getString("version");
            if (!board.matches("[A-Za-z0-9._-]{1,32}") || version.isEmpty()) throw new IOException();
            String state = pool ? data.getJSONArray("pools").toString()
                    : data.getString(AUTO_FAN) + ":" + data.getString(TARGET);
            return new Settings(data, mac + "/" + board + "/" + version, state);
        }

        boolean unchanged(Settings other) {
            return identity.equals(other.identity) && state.equals(other.state);
        }

        boolean matches(Settings after, int slot, JSONObject sent) throws JSONException {
            if (!identity.equals(after.identity)) return false;
            if (slot < 0) {
                return sent.get(AUTO_FAN).equals(after.data.opt(AUTO_FAN))
                        && sent.get(TARGET).equals(after.data.opt(TARGET));
            }
            JSONObject selected = findPool(after.data.getJSONArray("pools"), slot);
            if (selected == null) return false;
            for (String key : new String[]{"stratumURL", "stratumPort", "stratumUser", "stratumProtocol"}) {
                if (!sent.get(key).equals(selected.opt(key))) return false;
            }
            return true;
        }

        private static JSONObject findPool(JSONArray pools, int slot) throws JSONException {
            JSONObject selected = null;
            boolean indexed = false;
            for (int i = 0; i < pools.length(); i++) {
                JSONObject item = pools.getJSONObject(i);
                if (!item.has("id")) continue;
                indexed = true;
                if (item.getInt("id") == slot) {
                    if (selected != null) return null;
                    selected = item;
                }
            }
            return indexed ? selected : pools.optJSONObject(slot);
        }
    }

    private void editor(String warning) {
        LinearLayout box=owner.column(); box.setPadding(owner.dp(20),0,owner.dp(20),0);
        owner.text(box,warning,14,owner.ink,false);
        String[] keys=pool?new String[]{"slot","server","port","user"}:new String[]{"target"};
        String[] hints=pool?new String[]{"Slot 0–7","SV1 server","Port","Worker"}:new String[]{"Target in °C (35–66)"};
        EditText[] inputs=new EditText[keys.length];
        for(int i=0;i<keys.length;i++) {
            EditText input=new EditText(owner); input.setHint(hints[i]); input.setSingleLine(true);
            input.setImportantForAutofill(android.view.View.IMPORTANT_FOR_AUTOFILL_NO);
            input.setSaveEnabled(false); inputs[i]=input; box.addView(input);
        }
        CheckBox agree=new CheckBox(owner); agree.setText("I understand the risks and want to review"); box.addView(agree);
        ScrollView scroll=new ScrollView(owner); scroll.addView(box);
        AlertDialog sheet=new AlertDialog.Builder(owner).setTitle(pool?"Replace pool slot":"Automatic cooling")
            .setView(scroll).setNegativeButton("Cancel",null).setPositiveButton("Review",null).show();
        sheet.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(v->{
            if(!current()) { sheet.dismiss(); owner.toast("Review expired. Start again."); return; }
            if(!agree.isChecked()) { owner.toast("Read and acknowledge the warning first."); return; }
            try {
                JSONObject choices=new JSONObject().put("kind",pool?"pool":"cooling").put("acknowledged","yes");
                for(int i=0;i<keys.length;i++) choices.put(keys[i],inputs[i].getText().toString().trim());
                String payload=Fleet.swift(9,choices.toString().getBytes(StandardCharsets.UTF_8));
                int slot = pool ? choices.getInt("slot") : -1;
                if (before.matches(before, slot, new JSONObject(payload))) {
                    owner.toast("These settings are already in use. Nothing sent.");
                    return;
                }
                String path=pool?"/api/system/pools/"+slot:"/api/system";
                String verb=pool?"PUT":"PATCH";
                sheet.dismiss();
                new AlertDialog.Builder(owner).setTitle("Review changes to "+host)
                    .setMessage(verb+" "+path+"\n"+new JSONObject(payload).toString(2)+"\n\n"+warning+"\nThis sends unencrypted HTTP on your local network.")
                    .setNegativeButton("Cancel",null).setPositiveButton("Apply to miner",(d,w)->apply(slot,payload)).show();
            } catch(Exception e) { owner.toast("Check all fields. No changes sent."); }
        });
    }
    private void confirmCurrentReview() throws IOException, InterruptedException,
            java.util.concurrent.ExecutionException, java.util.concurrent.TimeoutException {
        java.util.concurrent.FutureTask<Boolean> check = new java.util.concurrent.FutureTask<>(this::current);
        owner.runOnUiThread(check);
        if (!check.get(2, java.util.concurrent.TimeUnit.SECONDS) || Thread.currentThread().isInterrupted()) {
            throw new IOException();
        }
    }

    // Called once, only after revalidating the active review. A 2xx alone is not proof of a change.
    private static boolean sendAndVerify(String host, Settings before, int slot, String payload) throws IOException, JSONException {
        if (slot < -1 || slot > 7) throw new IOException();
        URL url = new URL(Fleet.endpoint(host), slot < 0 ? "/api/system" : "/api/system/pools/" + slot);
        HttpURLConnection c = Fleet.open(url);
        try {
            byte[] bytes = payload.getBytes(StandardCharsets.UTF_8);
            c.setReadTimeout(5000);
            c.setRequestMethod(slot < 0 ? "PATCH" : "PUT");
            c.setRequestProperty("Content-Type", "application/json");
            c.setDoOutput(true);
            c.setFixedLengthStreamingMode(bytes.length);
            try (OutputStream out = c.getOutputStream()) { out.write(bytes); }
            int status = c.getResponseCode();
            if (status < 200 || status >= 300) return false;
        } finally { c.disconnect(); }
        return before.matches(Settings.read(host, slot >= 0), slot, new JSONObject(payload));
    }

    private void apply(int slot, String payload) {
        if(!current()||used||owner.checking) {owner.toast("Review expired. Nothing sent.");return;}
        used=true; owner.checking=true;
        owner.workers.submit(()->{
            String message="Could not reverify the same device and settings. No change sent.";
            try {
                if (!before.unchanged(Settings.read(host, pool))) throw new IOException();
                confirmCurrentReview();
                message = "Outcome unknown. Check the miner before doing anything else.";
                boolean verified = sendAndVerify(host, before, slot, payload);
                message = verified ? "Settings verified on the miner."
                        : "Change not confirmed. Refresh the miner before retrying.";
            } catch (InterruptedException cancelled) {
                Thread.currentThread().interrupt();
            } catch (Exception ignored) { /* Do not expose sensitive device details or retry. */ }
            String result=message;
            owner.runOnUiThread(()->{owner.checking=false;if(owner.active)owner.toast(result);});
        });
    }
}
