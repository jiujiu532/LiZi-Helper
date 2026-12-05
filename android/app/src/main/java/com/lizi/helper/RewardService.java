package com.lizi.helper;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.util.Log;
import android.widget.TextView;

import java.io.BufferedReader;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.util.Random;
import org.json.JSONObject;

/**
 * 领奖核心逻辑（独立 Service，可前台跑也可直接调用静态方法）
 * API：GET https://mh.lizimh.net/app/api/ad/reward/progress 与 /query
 * 服务端仅校验 Authorization JWT；transId=32hex_userId_毫秒
 */
public class RewardService extends Service {

    static final String BASE = "https://mh.lizimh.net";
    static final String TAG = "LiziHelper";
    static final int MAX_QUERY = 12;
    /** 当前线程的账号 id，状态行前缀 [accountId] 给 Dart 对环。 */
    static final ThreadLocal<String> ACCOUNT_TAG = new ThreadLocal<>();

    @Override
    public IBinder onBind(Intent i) { return null; }

    @Override
    public int onStartCommand(Intent i, int f, int id) {
        startAsForeground();
        String jwt = getSharedPreferences(HelperPlugin.PREF, MODE_PRIVATE)
                .getString(HelperPlugin.KEY_JWT, "");
        String accountId = "";
        if (i != null) {
            String extra = i.getStringExtra(HelperPlugin.EXTRA_ACCOUNT_ID);
            if (extra != null) accountId = extra;
        }
        if (accountId.isEmpty()) {
            String stored = getSharedPreferences(HelperPlugin.PREF, MODE_PRIVATE)
                    .getString(HelperPlugin.KEY_ACCOUNT_ID, "");
            if (stored != null) accountId = stored;
        }
        bg(new ServiceClaim(this, jwt, accountId));
        return START_NOT_STICKY;
    }

    static final class ServiceClaim implements Runnable {
        final RewardService svc;
        final String jwt;
        final String accountId;

        ServiceClaim(RewardService svc, String jwt, String accountId) {
            this.svc = svc;
            this.jwt = jwt;
            this.accountId = accountId == null ? "" : accountId;
        }

        @Override
        public void run() {
            ACCOUNT_TAG.set(accountId);
            try {
                new ClaimTask(svc, jwt, null).run();
            } finally {
                ACCOUNT_TAG.remove();
                try {
                    svc.stopForeground(true);
                } catch (Exception ignored) { }
                svc.stopSelf();
            }
        }
    }

    void startAsForeground() {
        try {
            NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            NotificationChannel ch = new NotificationChannel("reward", "奖励通知",
                    NotificationManager.IMPORTANCE_LOW);
            nm.createNotificationChannel(ch);
            Notification n = new Notification.Builder(this, "reward")
                    .setSmallIcon(android.R.drawable.ic_popup_reminder)
                    .setContentTitle("栗子助手")
                    .setContentText("正在领取每日奖励")
                    .build();
            startForeground(1001, n);
        } catch (Exception ignored) { }
    }

    // ---------- 静态核心 ----------

    static String httpGet(String url, String jwt) throws Exception {
        HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
        c.setRequestProperty("authorization", jwt == null ? "" : jwt);
        c.setRequestProperty("user-agent", "Dart/3.5 (dart:io)");
        c.setConnectTimeout(15000);
        c.setReadTimeout(15000);
        int code = c.getResponseCode();
        java.io.InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
        if (in == null) {
            return "{\"code\":" + code + ",\"msg\":\"HTTP " + code + " 空响应\"}";
        }
        BufferedReader r = new BufferedReader(new InputStreamReader(in, "UTF-8"));
        StringBuilder sb = new StringBuilder();
        String line;
        while ((line = r.readLine()) != null) sb.append(line);
        r.close();
        return sb.toString();
    }

    /** 顶层 code，禁止 unwrap 到 data 后再读（query 成功常为 {"code":200}） */
    static long topCode(String rawJson) {
        try {
            return new JSONObject(rawJson).optLong("code", -1);
        } catch (Exception e) {
            return -1;
        }
    }

    static JSONObject dataObj(String rawJson) {
        try {
            JSONObject o = new JSONObject(rawJson);
            JSONObject data = o.optJSONObject("data");
            return data != null ? data : new JSONObject();
        } catch (Exception e) {
            return new JSONObject();
        }
    }

    static long dataLong(JSONObject data, String key) {
        return data.optLong(key, -1);
    }

    static String dataStr(JSONObject data, String key) {
        return data.optString(key, "");
    }

    /** JWT payload Base64URL → JSON 字段 userId（数字或字符串均可） */
    public static String parseJwtUserId(String jwt) {
        try {
            if (jwt == null) return "";
            String[] parts = jwt.split("\\.");
            if (parts.length < 2) return "";
            String p = parts[1];
            while (p.length() % 4 != 0) p += "=";
            byte[] d = android.util.Base64.decode(
                    p, android.util.Base64.URL_SAFE | android.util.Base64.NO_WRAP);
            JSONObject payload = new JSONObject(new String(d, "UTF-8"));
            if (!payload.has("userId") || payload.isNull("userId")) return "";
            return String.valueOf(payload.get("userId"));
        } catch (Exception e) {
            return "";
        }
    }

    /** 打开 App / 定时触发入口 */
    public static void claim(Context ctx, String jwt, TextView status) {
        bg(new ClaimTask(ctx, jwt, status));
    }

    public static void queryOnly(Context ctx, String jwt, TextView status) {
        bg(new QueryOnlyTask(ctx, jwt, status));
    }

    static final class ClaimTask implements Runnable {
        final Context ctx;
        final String jwt;
        final TextView status;
        final String email;
        final String pwd;
        final boolean bindCfg;
        String token;

        ClaimTask(Context ctx, String jwt, TextView status) {
            this(ctx, jwt, status, "", "", true);
        }

        ClaimTask(Context ctx, String jwt, TextView status, String email, String pwd, boolean bindCfg) {
            this.ctx = ctx.getApplicationContext();
            this.jwt = jwt;
            this.status = status;
            this.email = email == null ? "" : email;
            this.pwd = pwd == null ? "" : pwd;
            this.bindCfg = bindCfg;
            this.token = jwt;
        }

        LoginClient.Result relogin() {
            if (!email.isEmpty() && !pwd.isEmpty()) {
                return LoginClient.refresh(ctx, email, pwd, bindCfg);
            }
            return LoginClient.refresh(ctx);
        }

        @Override
        public void run() {
            try {
                String token = jwt;
                this.token = token;
                String uid = parseJwtUserId(token);
                if (uid.isEmpty() || token == null || !token.startsWith("eyJ")) {
                    say(ctx, status, "JWT 缺失或无效，尝试用保存的账密重登…");
                    LoginClient.Result refreshed = relogin();
                    if (!refreshed.ok) {
                        say(ctx, status, "重登失败: " + refreshed.message);
                        return;
                    }
                    token = refreshed.token;
                    this.token = token;
                    uid = parseJwtUserId(token);
                    if (uid.isEmpty()) {
                        say(ctx, status, "JWT 无效（解析不出 userId）");
                        return;
                    }
                }
                String today = new java.text.SimpleDateFormat("yyyy-MM-dd",
                        java.util.Locale.US).format(new java.util.Date());

                String p = httpGet(BASE + "/app/api/ad/reward/progress?t=" + epochSec(), token);
                long pcode = topCode(p);
                if (pcode == 401) {
                    say(ctx, status, "JWT 失效，尝试用保存的账密重登…");
                    LoginClient.Result refreshed = relogin();
                    if (!refreshed.ok) {
                        say(ctx, status, "重登失败: " + refreshed.message);
                        return;
                    }
                    token = refreshed.token;
                    this.token = token;
                    uid = parseJwtUserId(token);
                    p = httpGet(BASE + "/app/api/ad/reward/progress?t=" + epochSec(), token);
                    pcode = topCode(p);
                }
                if (pcode != 200 && pcode != 201) {
                    say(ctx, status, "progress 异常 code=" + pcode + " body=" + p);
                    return;
                }
                JSONObject data = dataObj(p);
                long cc = dataLong(data, "completed_count");
                long dl = dataLong(data, "daily_limit");
                String rd = dataStr(data, "reward_date");
                if (!rd.equals(today)) {
                    say(ctx, status, "服务端日期未刷新(" + rd + ")，稍后重试");
                    return;
                }
                if (cc >= dl && dl > 0) {
                    say(ctx, status, "今日已完成 " + cc + "/" + dl + "，全天畅读已解锁");
                    markDone(ctx);
                    return;
                }
                sleepUntilCooldown(ctx, status, dataLong(data, "cooldown_until"));

                for (int n = 1; n <= MAX_QUERY; n++) {
                    String tx = randomHex() + "_" + uid + "_" + System.currentTimeMillis();
                    String r = httpGet(BASE + "/app/api/ad/reward/query?transId=" +
                            URLEncoder.encode(tx, "UTF-8") + "&t=" + epochSec(), token);
                    long code = topCode(r);
                    Log.i(TAG, "query#" + n + " transId=" + tx + " code=" + code);
                    if (code == 401) {
                        say(ctx, status, "query 401，尝试用保存的账密重登…");
                        LoginClient.Result refreshed = relogin();
                        if (!refreshed.ok) {
                            say(ctx, status, "重登失败: " + refreshed.message);
                            return;
                        }
                        token = refreshed.token;
                        this.token = token;
                        uid = parseJwtUserId(token);
                        tx = randomHex() + "_" + uid + "_" + System.currentTimeMillis();
                        r = httpGet(BASE + "/app/api/ad/reward/query?transId=" +
                                URLEncoder.encode(tx, "UTF-8") + "&t=" + epochSec(), token);
                        code = topCode(r);
                        Log.i(TAG, "query#" + n + " retry transId=" + tx + " code=" + code);
                    }
                    if (code == 4006) {
                        say(ctx, status, "上报#" + n + " 仍在冷却(4006)，按服务端时间再等");
                        p = httpGet(BASE + "/app/api/ad/reward/progress?t=" + epochSec(), token);
                        long cu = dataLong(dataObj(p), "cooldown_until");
                        if (cu > epochSec()) {
                            sleepUntilCooldown(ctx, status, cu);
                        } else {
                            Thread.sleep(1000);
                        }
                        n--;
                        continue;
                    }
                    Thread.sleep(400);
                    p = httpGet(BASE + "/app/api/ad/reward/progress?t=" + epochSec(), token);
                    pcode = topCode(p);
                    if (pcode != 200 && pcode != 201) {
                        say(ctx, status, "上报#" + n + " 后 progress 异常 code=" + pcode);
                        return;
                    }
                    data = dataObj(p);
                    cc = dataLong(data, "completed_count");
                    dl = dataLong(data, "daily_limit");
                    say(ctx, status, "上报#" + n + " code=" + code + " → 进度 " + cc + "/" + dl);
                    if (cc >= dl && dl > 0) {
                        say(ctx, status, "今日奖励已全部到账（全天畅读解锁）");
                        markDone(ctx);
                        notifyDone(ctx, "今日奖励已到账", "进度 " + cc + "/" + dl + "，全天畅读已解锁");
                        return;
                    }
                    if (code != 200) {
                        say(ctx, status, "上报返回异常码 " + code + "，停止以免风控");
                        return;
                    }
                    sleepUntilCooldown(ctx, status, dataLong(data, "cooldown_until"));
                }
                say(ctx, status, "尝试 " + MAX_QUERY + " 次未刷满，稍后再试");
            } catch (Exception e) {
                say(ctx, status, "失败: " + e.getMessage());
            }
        }
    }

    static final class QueryOnlyTask implements Runnable {
        final Context ctx;
        final String jwt;
        final TextView status;

        QueryOnlyTask(Context ctx, String jwt, TextView status) {
            this.ctx = ctx.getApplicationContext();
            this.jwt = jwt;
            this.status = status;
        }

        @Override
        public void run() {
            try {
                String token = jwt;
                String p = httpGet(BASE + "/app/api/ad/reward/progress?t=" + epochSec(), token);
                long pcode = topCode(p);
                if (pcode == 401) {
                    LoginClient.Result refreshed = LoginClient.refresh(ctx);
                    if (!refreshed.ok) {
                        say(ctx, status, "查询失败（重登失败）: " + refreshed.message);
                        return;
                    }
                    token = refreshed.token;
                    p = httpGet(BASE + "/app/api/ad/reward/progress?t=" + epochSec(), token);
                    pcode = topCode(p);
                }
                JSONObject data = dataObj(p);
                say(ctx, status, "code=" + pcode + " 今日 "
                        + dataLong(data, "completed_count") + "/"
                        + dataLong(data, "daily_limit")
                        + "  (reward_date=" + dataStr(data, "reward_date") + ")");
            } catch (Exception e) {
                say(ctx, status, "查询失败: " + e.getMessage());
            }
        }
    }

    static final class AppendStatus implements Runnable {
        final TextView status;
        final String text;

        AppendStatus(TextView status, String text) {
            this.status = status;
            this.text = text;
        }

        @Override
        public void run() {
            status.append("\n" + text);
        }
    }

    static void markDone(Context ctx) {
        String today = new java.text.SimpleDateFormat("yyyy-MM-dd",
                java.util.Locale.US).format(new java.util.Date());
        ctx.getSharedPreferences(HelperPlugin.PREF, Context.MODE_PRIVATE)
                .edit().putString(HelperPlugin.KEY_LAST, today).commit();
    }

    static void notifyDone(Context ctx, String title, String text) {
        try {
            NotificationManager nm = (NotificationManager) ctx.getSystemService(Context.NOTIFICATION_SERVICE);
            NotificationChannel ch = new NotificationChannel("reward", "奖励通知",
                    NotificationManager.IMPORTANCE_DEFAULT);
            nm.createNotificationChannel(ch);
            Notification n = new Notification.Builder(ctx, "reward")
                    .setSmallIcon(android.R.drawable.ic_popup_reminder)
                    .setContentTitle(title).setContentText(text).build();
            nm.notify(2001, n);
        } catch (Exception ignored) { }
    }

    static String randomHex() {
        Random r = new Random();
        StringBuilder sb = new StringBuilder(32);
        for (int i = 0; i < 32; i++) sb.append("0123456789abcdef".charAt(r.nextInt(16)));
        return sb.toString();
    }

    /** 等到 cooldown_until（unix 秒）再加 1s 缓冲；已到期则立刻返回。服务端期内 query 为 4006。 */
    static void sleepUntilCooldown(Context ctx, TextView status, long cooldownUntil) throws InterruptedException {
        if (cooldownUntil <= 0) return;
        long now = epochSec();
        if (cooldownUntil <= now) return;
        long wait = cooldownUntil - now + 1;
        say(ctx, status, "冷却 " + wait + "s（等到服务端 cooldown_until）");
        Thread.sleep(wait * 1000L);
    }

    static long epochSec() { return System.currentTimeMillis() / 1000L; }

    static void bg(Runnable r) { new Thread(r).start(); }

    static void say(Context ctx, TextView status, String text) {
        String tag = ACCOUNT_TAG.get();
        String line = (tag != null && !tag.isEmpty()) ? ("[" + tag + "] " + text) : text;
        if (status != null) {
            Handler h = new Handler(Looper.getMainLooper());
            h.post(new AppendStatus(status, line));
        }
        Log.i(TAG, line);
        HelperPlugin.emitStatus(line);
    }
}
