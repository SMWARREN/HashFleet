package app.hashfleet.preview;

import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import org.json.*;

final class Fleet {
    static { System.loadLibrary("fleet"); }
    private static native byte[] call(int operation, byte[] input);

    static String swift(int operation, byte[] input) throws IOException {
        byte[] result = call(operation, input);
        if (result == null) throw new IOException("Invalid input");
        return new String(result, StandardCharsets.UTF_8);
    }

    static JSONArray demo() throws IOException, JSONException {
        return new JSONArray(swift(0, new byte[0]));
    }

    static JSONObject totals(JSONArray readings) throws IOException, JSONException {
        JSONArray miners=new JSONArray();
        for(int i=0;i<readings.length();i++) {
            JSONObject row=readings.getJSONObject(i);
            if(!row.optBoolean("cpu")) miners.put(new JSONObject().put("rate",row.opt("rate")).put("watts",row.opt("watts")));
        }
        return new JSONObject(swift(3, miners.toString().getBytes(StandardCharsets.UTF_8)));
    }

    static URL endpoint(String address) throws IOException {
        return new URL(swift(2, address.getBytes(StandardCharsets.UTF_8)));
    }

    static JSONObject read(String address) throws IOException, JSONException {
        return read(address,false,null);
    }
    static JSONObject read(String address,boolean cpu,String expected) throws IOException,JSONException {
        URL base=endpoint(address);
        if(cpu) {
            JSONObject result = new JSONObject(swift(12,get(new URL(base,"/2/summary")))).put("cpu",true);
            if (result.has("rate")) result.getJSONObject("metrics").put("Hashrate", Archive.rate(result.getDouble("rate"),true));
            return result;
        }
        byte[] data=get(base);
        JSONObject result=new JSONObject(swift(1,data));
        String identity=null;
        try { identity=swift(11,data); } catch(IOException absent) { /* not eligible for scheduled reads */ }
        if(expected!=null && !expected.equals(identity)) throw new IOException("Device changed");
        if(identity!=null) result.put("pin",identity);
        return result;
    }

    // AxeOS uses HTTP. Recheck the final destination after resolving any relative path,
    // using the same private IPv4 validator as discovery and manual entry.
    static HttpURLConnection open(URL url) throws IOException {
        if (url.getUserInfo() != null) throw new IOException("Credentials in URL");
        if ("http".equals(url.getProtocol())) {
            URL miner = endpoint(url.getAuthority());
            if (!miner.getHost().equals(url.getHost()) || miner.getPort() != url.getPort()) {
                throw new IOException("Unexpected miner address");
            }
        } else if (!"https".equals(url.getProtocol())) {
            throw new IOException("Unsupported protocol");
        }
        HttpURLConnection request = (HttpURLConnection) url.openConnection(Proxy.NO_PROXY);
        request.setInstanceFollowRedirects(false);
        request.setUseCaches(false);
        request.setConnectTimeout(3000);
        return request;
    }

    static byte[] get(URL url) throws IOException {
        HttpURLConnection request = open(url);
        request.setReadTimeout(4000);
        request.setRequestMethod("GET");
        final int limit = 1024 * 1024;
        long deadline = android.os.SystemClock.elapsedRealtime() + 8000;
        try {
            if (request.getResponseCode() != 200 || request.getContentLengthLong() > limit)
                throw new IOException("Unexpected response");
            try (InputStream input = request.getInputStream()) {
                ByteArrayOutputStream data = new ByteArrayOutputStream();
                byte[] block = new byte[8192];
                for (int n; (n = input.read(block)) != -1; ) {
                    if (data.size() + n > limit || Thread.currentThread().isInterrupted()
                        || android.os.SystemClock.elapsedRealtime() > deadline)
                        throw new IOException("Reading interrupted");
                    data.write(block, 0, n);
                }
                return data.toByteArray();
            }
        } finally { request.disconnect(); }
    }
}
