package app.hashfleet.preview;

import android.app.AlertDialog;
import android.text.InputType;
import android.widget.*;
import java.io.IOException;
import java.net.URL;
import java.nio.charset.StandardCharsets;

/** Manual lookups only. Neither roster entries nor device responses populate the account field. */
final class Pools {
    private enum Source {
        CK("CKPool summary", "raw.stats.ckpool.org", "/pool/pool.status", 14),
        CK_USER("CKPool account", "raw.stats.ckpool.org", "/users/", 15),
        FURY("SoloFury summary", "solofury.com", "/api-btc/pool", 16),
        FURY_USER("SoloFury account", "solofury.com", "/api-btc/client/", 17),
        FEES("Recommended fees", "mempool.space", "/api/v1/fees/recommended", 18),
        BACKLOG("Mempool backlog", "mempool.space", "/api/mempool", 19),
        TIP("Block height", "mempool.space", "/api/blocks/tip/height", 20),
        PRICE("Bitcoin price", "mempool.space", "/api/v1/prices", 21);
        final String title, host, path;
        final int parser;
        Source(String title, String host, String path, int parser) {
            this.title=title; this.host=host; this.path=path; this.parser=parser;
        }
        boolean account() { return this==CK_USER || this==FURY_USER; }
    }
    static void controls(MainActivity a) {
        LinearLayout panel = a.card();
        a.text(panel,"Bitcoin network & pools",19,a.ink,true);
        a.text(panel,a.demo ? "Sample statistics only. No public requests." :
            "Choose one public data source. Account addresses are entered manually and not saved.",14,a.quiet,false);
        if (a.demo) {
            a.action(a.body,"Sample pool statistics",false,() -> {
                try {
                    String sample = Fleet.swift(14,"{\"Users\":12,\"Workers\":19,\"hashrate1hr\":\"1.2P\"}".getBytes(StandardCharsets.UTF_8));
                    new AlertDialog.Builder(a).setTitle("Sample pool statistics").setMessage(sample).setPositiveButton("Close",null).show();
                } catch(IOException invalid) { a.toast("Sample unavailable"); }
            });
        } else for(Source source : Source.values()) {
            a.action(a.body,source.title,false,() -> {
                if (source.account()) enter(a,source); else confirm(a,source,"");
            });
        }
    }
    private static void enter(MainActivity a,Source source) {
        EditText address = new EditText(a);
        address.setSingleLine(true);
        address.setHint("Public Bitcoin address");
        address.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_VISIBLE_PASSWORD | InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS);
        address.setImportantForAutofill(android.view.View.IMPORTANT_FOR_AUTOFILL_NO);
        address.setSaveEnabled(false);
        AlertDialog dialog = new AlertDialog.Builder(a).setTitle(source.title)
            .setMessage("Mainnet only. No worker suffix, secret keys or recovery phrases. The first check stays on this phone.")
            .setView(address).setPositiveButton("Check address",null).setNegativeButton("Cancel",null).show();
        address.requestFocus();
        dialog.getButton(AlertDialog.BUTTON_POSITIVE).setOnClickListener(view -> {
            try {
                String validated = Fleet.swift(13,address.getText().toString().getBytes(StandardCharsets.UTF_8));
                address.setText(""); dialog.dismiss(); confirm(a,source,validated);
            } catch(IOException invalid) { address.setError("Invalid Bitcoin address"); }
        });
    }
    private static void confirm(MainActivity a,Source source,String address) {
        int epoch = a.lifecycle;
        String note = source.account() ? "The provider receives the public Bitcoin address ending in " +
            address.substring(address.length()-6) + " and your IP address." : "The provider receives your IP address only, not miner data.";
        new AlertDialog.Builder(a).setTitle("Contact "+source.host+"?").setMessage(note+" One HTTPS request. No saved lookup history.")
            .setNegativeButton("Cancel",null).setPositiveButton("Fetch",(d,w) -> {
                if (a.demo || !a.active || a.lifecycle!=epoch || a.checking || !a.page.equals("Network insights")) return;
                a.checking=true;
                a.toast("Fetching "+source.title);
                a.workers.submit(() -> {
                    String body;
                    try {
                        URL url=new URL("https",source.host,source.path+address);
                        body=Fleet.swift(source.parser,Fleet.get(url))+"\n\n"+source.host+"\nFetched "+new java.util.Date();
                    } catch (IOException e) { body="Could not verify a response. Check connectivity or try again later."; }
                    String message=body;
                    a.runOnUiThread(() -> {
                        a.checking=false;
                        if (a.active && a.lifecycle==epoch && !a.demo && a.page.equals("Network insights"))
                            new AlertDialog.Builder(a).setTitle(source.title).setMessage(message).setPositiveButton("Close",null).show();
                    });
                });
            }).show();
    }
}
