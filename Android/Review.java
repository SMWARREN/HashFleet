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
    private String identity;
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
        a.checking=true;
        a.workers.submit(()->{
            try {
                r.identity=r.verify();
                String warning=pool?Fleet.swift(10,new byte[0]):"Enables automatic fan control and sets the target temperature. Check cooling and hardware limits first.";
                a.runOnUiThread(()->{a.checking=false; if(r.current()) r.editor(warning);});
            } catch(Exception e) { a.runOnUiThread(()->{a.checking=false; if(r.current()) a.toast("No verified device identity or supported settings. Nothing sent.");}); }
        });
    }
    private String verify() throws Exception {
        byte[] info=Fleet.get(Fleet.endpoint(host));
        Fleet.swift(1,info);
        JSONObject data=new JSONObject(new String(info,StandardCharsets.UTF_8));
        String mac=data.getString("macAddr").replace(":","").replace("-","");
        String board=data.getString("boardVersion"), version=data.getString("version");
        if(!mac.matches("[a-fA-F0-9]{12}") || mac.matches("0+|[fF]+") || !board.matches("[A-Za-z0-9._-]{1,32}")
            || version.isEmpty()) throw new IOException();
        if(pool && data.optJSONArray("pools")==null) throw new IOException();
        if(!pool && (!data.has("autofanspeed") || !data.has("temptarget"))) throw new IOException();
        return mac+"/"+board+"/"+version+"/"+(pool?data.optJSONArray("pools").toString():data.optString("autofanspeed")+":"+data.optString("temptarget"));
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
                String path=pool?"/api/system/pools/"+choices.getInt("slot"):"/api/system";
                String verb=pool?"PUT":"PATCH";
                sheet.dismiss();
                new AlertDialog.Builder(owner).setTitle("Review changes to "+host)
                    .setMessage(verb+" "+path+"\n"+new JSONObject(payload).toString(2)+"\n\n"+warning+"\nThis sends unencrypted HTTP on your local network.")
                    .setNegativeButton("Cancel",null).setPositiveButton("Apply to miner",(d,w)->apply(verb,path,payload)).show();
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

    private void apply(String verb,String path,String payload) {
        if(!current()||used||owner.checking) {owner.toast("Review expired. Nothing sent.");return;}
        used=true; owner.checking=true;
        owner.workers.submit(()->{
            String message="Could not reverify the same device and settings. No change sent.";
            try {
                if(!identity.equals(verify())) throw new IOException();
                confirmCurrentReview();
                URL url=new URL(Fleet.endpoint(host),path);
                HttpURLConnection c = Fleet.open(url);
                try {
                    byte[] bytes=payload.getBytes(StandardCharsets.UTF_8);
                    c.setReadTimeout(5000);
                    c.setRequestMethod(verb);c.setRequestProperty("Content-Type","application/json");
                    c.setDoOutput(true);c.setFixedLengthStreamingMode(bytes.length);
                    message="Outcome unknown. Check the miner before doing anything else.";
                    try(OutputStream out=c.getOutputStream()) {out.write(bytes);}
                    int status=c.getResponseCode();
                    message=status>=200 && status<300 ? "Request accepted. Verify settings on the device." : "Device returned HTTP "+status+". Check settings before retrying.";
                } finally {c.disconnect();}
            } catch (InterruptedException cancelled) {
                Thread.currentThread().interrupt();
            } catch (Exception ignored) { /* Do not expose sensitive device details or retry. */ }
            String result=message;
            owner.runOnUiThread(()->{owner.checking=false;if(owner.active)owner.toast(result);});
        });
    }
}
