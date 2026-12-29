package com.lizi.helper;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.Service;
import android.content.Context;
import android.content.Intent;
import android.content.pm.ServiceInfo;
import android.os.Build;
import android.os.IBinder;
import android.os.PowerManager;
import android.util.Log;
import android.widget.TextView;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.TimeZone;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.ThreadLocalRandom;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * 领奖核心逻辑（独立 Service，可前台定时批量跑也可直接调用静态方法）
 * API：GET https://mh.lizimh.net/app/api/ad/reward/progress 与 /query
 * 服务端仅校验 Authorization JWT；transId=32hex_userId_毫秒
 */
public class RewardService extends Service {

    static final String BASE = "https://mh.lizimh.net";
    static final String TAG = "LiziHelper";
    static final int MAX_QUERY = 12;
    static final int MAX_4006_RETRY = 6;
    static final int MAX_BG_LANES = 4;
    static final int MAX_STORED_SESSIONS = 2000;
    static final String STORE_FILE = "lizi_store.json";
    static final String CH_PROGRESS = "reward_progress";
    static final String CH_DONE = "reward_done";
    static final int NOTIF_PROGRESS_ID = 1001;
    static final int NOTIF_DONE_ID = 2001;

    /** 当前线程的账号 id，状态行前缀 [accountId] 给 Dart 对环。 */
    static final ThreadLocal<String> ACCOUNT_TAG = new ThreadLocal<>();

    private static final AtomicBoolean SERVICE_RUNNING = new AtomicBoolean(false);
    private static final Object STORE_IO_LOCK = new Object();

    @Override
    public IBinder onBind(Intent i) { return null; }

    @Override
    public int onStartCommand(Intent i, int f, int startId) {
        startAsForeground("正在准备定时领取…");
        if (!SERVICE_RUNNING.compareAndSet(false, true)) {
            Log.i(TAG, "RewardService already running, skip duplicate trigger");
            return START_NOT_STICKY;
        }
        String fallbackAccountId = "";
        if (i != null) {
            String extra = i.getStringExtra(HelperPlugin.EXTRA_ACCOUNT_ID);
            if (extra != null) fallbackAccountId = extra;
        }
        if (fallbackAccountId.isEmpty()) {
            String stored = getSharedPreferences(HelperPlugin.PREF, MODE_PRIVATE)
                    .getString(HelperPlugin.KEY_ACCOUNT_ID, "");
            if (stored != null) fallbackAccountId = stored;
        }
        bg(new ScheduledSweepTask(this, startId, fallbackAccountId));
        return START_NOT_STICKY;
    }

    /**
     * 定时闹钟后台批量领取任务：
     * 1. 持有有上限的 PARTIAL_WAKE_LOCK（15 分钟超时），避免 Doze 冻结 60s 冷却等待；
     * 2. 读取 lizi_store.json 中全部未领满的有效账号（兼容无 store 时降级读旧 cfg）；
     * 3. 限制后台并发上限（最多 4 路），控内存、稳网络；
     * 4. 领取结果（更新后的 jwt/userId 与新 Session）原子写回 lizi_store.json。
     */
    static final class ScheduledSweepTask implements Runnable {
        final RewardService svc;
        final int startId;
        final String fallbackAccountId;

        ScheduledSweepTask(RewardService svc, int startId, String fallbackAccountId) {
            this.svc = svc;
            this.startId = startId;
            this.fallbackAccountId = fallbackAccountId == null ? "" : fallbackAccountId;
        }

        @Override
        public void run() {
            PowerManager.WakeLock wl = acquireWakeLock(svc);
            try {
                runSweep();
            } catch (Exception e) {
                Log.e(TAG, "ScheduledSweepTask error: " + e.getMessage());
            } finally {
                releaseWakeLock(wl);
                SERVICE_RUNNING.set(false);
                try {
                    if (Build.VERSION.SDK_INT >= 24) {
                        svc.stopForeground(STOP_FOREGROUND_REMOVE);
                    } else {
                        svc.stopForeground(true);
                    }
                } catch (Exception ignored) { }
                svc.stopSelf(startId);
            }
        }

        private void runSweep() throws Exception {
            Context app = svc.getApplicationContext();
            List<StoreAccount> accounts = new ArrayList<>();
            int lanes = 1;
            String currentAccountId = "";
            boolean isPreview = false;
            boolean hasStore = false;

            JSONObject storeJson = readStoreJson(app);
            if (storeJson != null) {
                hasStore = true;
                isPreview = storeJson.optBoolean("preview", false);
                currentAccountId = storeJson.optString("currentAccountId", "");
                int configuredLanes = storeJson.optInt("claimLanes", 1);
                lanes = Math.max(1, Math.min(configuredLanes, MAX_BG_LANES));

                if (!isPreview) {
                    String today = todayLocalKey();
                    Set<String> fullToday = findFullTodayAccounts(storeJson.optJSONArray("sessions"), today);
                    JSONArray arr = storeJson.optJSONArray("accounts");
                    if (arr != null) {
                        for (int idx = 0; idx < arr.length(); idx++) {
                            JSONObject a = arr.optJSONObject(idx);
                            if (a == null) continue;
                            String id = a.optString("id", "");
                            String email = a.optString("email", "").trim();
                            String pwd = a.optString("password", "");
                            String jwt = a.optString("jwt", "");
                            if (id.isEmpty() || email.isEmpty()) continue;
                            if (isLegacyDemoAccount(id, email)) {
                                Log.i(TAG, "scheduled sweep skipped legacy demo account: " + id);
                                continue;
                            }
                            if (pwd.isEmpty() && !jwt.startsWith("eyJ")) continue;
                            if (fullToday.contains(id)) continue;
                            accounts.add(new StoreAccount(id, email, pwd, jwt));
                        }
                    }
                }
            }

            if (hasStore && isPreview) {
                Log.i(TAG, "scheduled sweep skipped: store is preview demo data");
                return;
            }

            if (hasStore && accounts.isEmpty()) {
                Log.i(TAG, "scheduled sweep: all accounts already full today or none configured");
                return;
            }

            // 兼容无 lizi_store.json 时回退旧单账号 cfg
            if (!hasStore) {
                String jwt = app.getSharedPreferences(HelperPlugin.PREF, MODE_PRIVATE)
                        .getString(HelperPlugin.KEY_JWT, "");
                String email = app.getSharedPreferences(HelperPlugin.PREF, MODE_PRIVATE)
                        .getString(HelperPlugin.KEY_ACCOUNT, "");
                String pwd = app.getSharedPreferences(HelperPlugin.PREF, MODE_PRIVATE)
                        .getString(HelperPlugin.KEY_PASSWORD, "");
                if (isLegacyDemoAccount("", email)
                        || ((email == null || email.trim().isEmpty())
                                && isLegacyDemoAccount(fallbackAccountId, ""))) {
                    Log.i(TAG, "scheduled sweep skipped: legacy cfg is demo account");
                    return;
                }
                if (email.isEmpty() && !jwt.startsWith("eyJ")) {
                    Log.i(TAG, "scheduled sweep skipped: no legacy account configured");
                    return;
                }
                ACCOUNT_TAG.set(fallbackAccountId);
                try {
                    ClaimTask single = new ClaimTask(app, jwt, null, email, pwd, true);
                    single.run();
                    if (single.finalOk) {
                        notifyDone(app, "今日奖励已到账",
                                "进度 " + single.finalCompleted + "/" + single.finalLimit + "，全天畅读已解锁");
                    }
                } finally {
                    ACCOUNT_TAG.remove();
                }
                return;
            }

            final int total = accounts.size();
            final AtomicInteger finished = new AtomicInteger(0);
            final AtomicInteger succeeded = new AtomicInteger(0);
            final List<AccountOutcome> outcomes = new ArrayList<>();
            final String curIdFinal = currentAccountId;

            svc.updateProgressNotification("正在定时领取 (0/" + total + ")…");
            Log.i(TAG, "scheduled sweep start: accounts=" + total + " lanes=" + lanes);

            ExecutorService pool = Executors.newFixedThreadPool(Math.min(lanes, total));
            CountDownLatch latch = new CountDownLatch(total);
            try {
                for (final StoreAccount acc : accounts) {
                    pool.execute(() -> {
                        ACCOUNT_TAG.set(acc.id);
                        long startedMs = System.currentTimeMillis();
                        try {
                            boolean bindCfg = acc.id.equals(curIdFinal);
                            ClaimTask task = new ClaimTask(app, acc.jwt, null, acc.email, acc.pwd, bindCfg);
                            task.run();
                            long endedMs = System.currentTimeMillis();
                            String outJwt = (task.token != null && task.token.startsWith("eyJ"))
                                    ? task.token : acc.jwt;
                            String outUid = parseJwtUserId(outJwt);
                            boolean ok = task.finalOk;
                            if (ok) succeeded.incrementAndGet();
                            synchronized (outcomes) {
                                outcomes.add(new AccountOutcome(
                                        acc.id, outJwt, outUid, startedMs, endedMs,
                                        ok, task.fromCount, task.finalCompleted,
                                        task.finalLimit, task.codes));
                            }
                        } catch (Exception e) {
                            Log.e(TAG, "scheduled account " + acc.id + " error: " + e.getMessage());
                        } finally {
                            ACCOUNT_TAG.remove();
                            int done = finished.incrementAndGet();
                            svc.updateProgressNotification("正在定时领取 (" + done + "/" + total + ")…");
                            latch.countDown();
                        }
                    });
                }
                latch.await();
            } finally {
                pool.shutdownNow();
            }

            if (!outcomes.isEmpty()) {
                persistOutcomesToStore(app, outcomes);
            }

            int okCount = succeeded.get();
            Log.i(TAG, "scheduled sweep done: ok=" + okCount + "/" + total);
            notifyDone(app,
                    okCount == total ? "定时领取已完成" : "定时领取结束",
                    "本次处理 " + total + " 个账号，成功 " + okCount + " 个");
        }
    }

    static final class StoreAccount {
        final String id;
        final String email;
        final String pwd;
        final String jwt;
        StoreAccount(String id, String email, String pwd, String jwt) {
            this.id = id;
            this.email = email;
            this.pwd = pwd;
            this.jwt = jwt;
        }
    }

    static final class AccountOutcome {
        final String accountId;
        final String jwt;
        final String userId;
        final long startedMs;
        final long endedMs;
        final boolean ok;
        final int fromCount;
        final int toCount;
        final int dailyLimit;
        final List<Integer> codes;

        AccountOutcome(String accountId, String jwt, String userId,
                long startedMs, long endedMs, boolean ok,
                int fromCount, int toCount, int dailyLimit, List<Integer> codes) {
            this.accountId = accountId;
            this.jwt = jwt;
            this.userId = userId;
            this.startedMs = startedMs;
            this.endedMs = endedMs;
            this.ok = ok;
            this.fromCount = fromCount;
            this.toCount = toCount;
            this.dailyLimit = dailyLimit;
            this.codes = codes;
        }
    }

    static PowerManager.WakeLock acquireWakeLock(Context ctx) {
        try {
            PowerManager pm = (PowerManager) ctx.getSystemService(Context.POWER_SERVICE);
            if (pm == null) return null;
            PowerManager.WakeLock wl = pm.newWakeLock(
                    PowerManager.PARTIAL_WAKE_LOCK, "lizi:reward_schedule");
            wl.setReferenceCounted(false);
            wl.acquire(15L * 60L * 1000L);
            return wl;
        } catch (Exception e) {
            Log.w(TAG, "acquireWakeLock failed: " + e.getMessage());
            return null;
        }
    }

    static void releaseWakeLock(PowerManager.WakeLock wl) {
        if (wl == null) return;
        try {
            if (wl.isHeld()) wl.release();
        } catch (Exception ignored) { }
    }

    static JSONObject readStoreJson(Context ctx) {
        synchronized (STORE_IO_LOCK) {
            File f = new File(ctx.getFilesDir(), STORE_FILE);
            if (!f.exists() || f.length() <= 0) return null;
            try (FileInputStream fis = new FileInputStream(f);
                 ByteArrayOutputStream bos = new ByteArrayOutputStream()) {
                byte[] buf = new byte[4096];
                int n;
                while ((n = fis.read(buf)) > 0) {
                    bos.write(buf, 0, n);
                }
                return new JSONObject(bos.toString("UTF-8"));
            } catch (Exception e) {
                Log.w(TAG, "readStoreJson failed: " + e.getMessage());
                return null;
            }
        }
    }

    /**
     * 判定是否为 v1.1.0 遗留演示账号（与 lib/data/store.dart 中历史演示标识保持镜像一致）。
     * 用于覆盖安装后尚未打开 Flutter UI 完成静默清理前，防止后台定时领奖误扫残留演示账号。
     */
    static boolean isLegacyDemoAccount(String id, String email) {
        if ("acc-demo-maple".equals(id) || "acc-demo-chest".equals(id)) {
            return true;
        }
        if (email != null) {
            String normalized = email.trim().toLowerCase(Locale.US);
            return "maple@lizi.demo".equals(normalized)
                    || "chestnut@lizi.demo".equals(normalized);
        }
        return false;
    }

    static Set<String> findFullTodayAccounts(JSONArray sessions, String todayKey) {
        Set<String> full = new HashSet<>();
        if (sessions == null) return full;
        SimpleDateFormat localDay = new SimpleDateFormat("yyyy-MM-dd", Locale.US);
        for (int i = 0; i < sessions.length(); i++) {
            JSONObject s = sessions.optJSONObject(i);
            if (s == null || !s.optBoolean("ok", false)) continue;
            int toCount = s.optInt("toCount", 0);
            int limit = s.optInt("dailyLimit", 0);
            if (limit <= 0 || toCount < limit) continue;
            String started = s.optString("startedAt", "");
            Date d = parseIsoDate(started);
            if (d != null && todayKey.equals(localDay.format(d))) {
                full.add(s.optString("accountId", ""));
            }
        }
        return full;
    }

    static Date parseIsoDate(String iso) {
        if (iso == null || iso.length() < 10) return null;
        String[] patterns = new String[] {
            "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
            "yyyy-MM-dd'T'HH:mm:ss'Z'",
            "yyyy-MM-dd'T'HH:mm:ss.SSS",
            "yyyy-MM-dd'T'HH:mm:ss"
        };
        String normalized = iso;
        // Trim microsecond precision (6 digits) to milliseconds (3 digits) for SimpleDateFormat
        int dot = normalized.indexOf('.');
        if (dot > 0) {
            int end = dot + 1;
            while (end < normalized.length() && Character.isDigit(normalized.charAt(end))) end++;
            String frac = normalized.substring(dot + 1, end);
            if (frac.length() > 3) frac = frac.substring(0, 3);
            while (frac.length() < 3) frac += "0";
            normalized = normalized.substring(0, dot + 1) + frac + normalized.substring(end);
        }
        for (String p : patterns) {
            try {
                SimpleDateFormat sdf = new SimpleDateFormat(p, Locale.US);
                if (p.endsWith("'Z'")) sdf.setTimeZone(TimeZone.getTimeZone("UTC"));
                return sdf.parse(normalized);
            } catch (Exception ignored) { }
        }
        return null;
    }

    static String formatIsoUtc(long epochMs) {
        SimpleDateFormat sdf = new SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US);
        sdf.setTimeZone(TimeZone.getTimeZone("UTC"));
        return sdf.format(new Date(epochMs));
    }

    static String todayLocalKey() {
        return new SimpleDateFormat("yyyy-MM-dd", Locale.US).format(new Date());
    }

    static void persistOutcomesToStore(Context ctx, List<AccountOutcome> outcomes) {
        synchronized (STORE_IO_LOCK) {
            JSONObject root = readStoreJson(ctx);
            if (root == null) return;
            try {
                Map<String, AccountOutcome> byAcc = new HashMap<>();
                for (AccountOutcome o : outcomes) byAcc.put(o.accountId, o);

                JSONArray accounts = root.optJSONArray("accounts");
                if (accounts != null) {
                    for (int i = 0; i < accounts.length(); i++) {
                        JSONObject a = accounts.optJSONObject(i);
                        if (a == null) continue;
                        AccountOutcome o = byAcc.get(a.optString("id", ""));
                        if (o == null) continue;
                        if (o.jwt != null && o.jwt.startsWith("eyJ")) {
                            a.put("jwt", o.jwt);
                        }
                        if (o.userId != null && !o.userId.isEmpty()) {
                            a.put("userId", o.userId);
                        }
                    }
                }

                JSONArray sessions = root.optJSONArray("sessions");
                if (sessions == null) {
                    sessions = new JSONArray();
                    root.put("sessions", sessions);
                }
                for (AccountOutcome o : outcomes) {
                    JSONObject s = new JSONObject();
                    s.put("id", "ses-bg-" + Long.toString(o.startedMs, 36) + "-" + randomHex().substring(0, 6));
                    s.put("accountId", o.accountId);
                    s.put("startedAt", formatIsoUtc(o.startedMs));
                    s.put("endedAt", formatIsoUtc(o.endedMs));
                    s.put("ok", o.ok);
                    s.put("fromCount", o.fromCount);
                    s.put("toCount", o.toCount);
                    s.put("dailyLimit", o.dailyLimit);
                    JSONArray codesArr = new JSONArray();
                    if (o.codes != null) {
                        for (Integer c : o.codes) codesArr.put(c.intValue());
                    }
                    s.put("codes", codesArr);
                    sessions.put(s);
                }

                // 滚动裁剪历史会话上限，避免多年运行后 JSON 无限膨胀
                if (sessions.length() > MAX_STORED_SESSIONS) {
                    JSONArray trimmed = new JSONArray();
                    int drop = sessions.length() - MAX_STORED_SESSIONS;
                    for (int i = drop; i < sessions.length(); i++) {
                        trimmed.put(sessions.get(i));
                    }
                    root.put("sessions", trimmed);
                }

                File target = new File(ctx.getFilesDir(), STORE_FILE);
                File tmp = new File(ctx.getFilesDir(), STORE_FILE + ".tmp");
                byte[] bytes = root.toString(2).getBytes("UTF-8");
                try (FileOutputStream fos = new FileOutputStream(tmp)) {
                    fos.write(bytes);
                    fos.getFD().sync();
                }
                if (target.exists() && !tmp.renameTo(target)) {
                    target.delete();
                    tmp.renameTo(target);
                }
            } catch (Exception e) {
                Log.e(TAG, "persistOutcomesToStore failed: " + e.getMessage());
            }
        }
    }

    int smallIconRes() {
        int id = getResources().getIdentifier("ic_launcher_foreground", "drawable", getPackageName());
        return id != 0 ? id : android.R.drawable.ic_popup_reminder;
    }

    void startAsForeground(String text) {
        try {
            NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            if (nm != null && Build.VERSION.SDK_INT >= 26) {
                NotificationChannel ch = new NotificationChannel(
                        CH_PROGRESS, "后台领奖进度", NotificationManager.IMPORTANCE_LOW);
                nm.createNotificationChannel(ch);
            }
            Notification n = buildProgressNotification(text);
            if (Build.VERSION.SDK_INT >= 29) {
                startForeground(NOTIF_PROGRESS_ID, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC);
            } else {
                startForeground(NOTIF_PROGRESS_ID, n);
            }
        } catch (Exception e) {
            Log.e(TAG, "startAsForeground failed: " + e.getMessage());
        }
    }

    void updateProgressNotification(String text) {
        try {
            NotificationManager nm = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
            if (nm != null) {
                nm.notify(NOTIF_PROGRESS_ID, buildProgressNotification(text));
            }
        } catch (Exception ignored) { }
    }

    Notification buildProgressNotification(String text) {
        Notification.Builder b = Build.VERSION.SDK_INT >= 26
                ? new Notification.Builder(this, CH_PROGRESS)
                : new Notification.Builder(this);
        return b.setSmallIcon(smallIconRes())
                .setContentTitle("栗子助手")
                .setContentText(text)
                .setOngoing(true)
                .build();
    }

    // ---------- 静态核心 ----------

    static String httpGet(String url, String jwt) throws Exception {
        HttpURLConnection c = null;
        try {
            c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestProperty("authorization", jwt == null ? "" : jwt);
            c.setRequestProperty("user-agent", "Dart/3.5 (dart:io)");
            c.setConnectTimeout(15000);
            c.setReadTimeout(15000);
            int code = c.getResponseCode();
            InputStream in = code >= 400 ? c.getErrorStream() : c.getInputStream();
            if (in == null) {
                return "{\"code\":" + code + ",\"msg\":\"HTTP " + code + " 空响应\"}";
            }
            try (BufferedReader r = new BufferedReader(new InputStreamReader(in, "UTF-8"))) {
                StringBuilder sb = new StringBuilder();
                String line;
                while ((line = r.readLine()) != null) sb.append(line);
                return sb.toString();
            }
        } finally {
            if (c != null) {
                try {
                    c.disconnect();
                } catch (Exception ignored) { }
            }
        }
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
        int fromCount = 0;
        int finalCompleted = 0;
        int finalLimit = 0;
        boolean finalOk = false;
        final List<Integer> codes = new ArrayList<>();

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
                String today = new SimpleDateFormat("yyyy-MM-dd", Locale.US).format(new Date());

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
                fromCount = cc > 0 ? (int) cc : 0;
                finalCompleted = fromCount;
                finalLimit = dl > 0 ? (int) dl : 0;
                String rd = dataStr(data, "reward_date");
                if (!rd.equals(today)) {
                    say(ctx, status, "服务端日期未刷新(" + rd + ")，稍后重试");
                    return;
                }
                if (cc >= dl && dl > 0) {
                    finalOk = true;
                    say(ctx, status, "今日已完成 " + cc + "/" + dl + "，全天畅读已解锁");
                    if (bindCfg) markDone(ctx);
                    return;
                }
                sleepUntilCooldown(ctx, status, dataLong(data, "cooldown_until"));

                int retry4006 = 0;
                for (int n = 1; n <= MAX_QUERY; n++) {
                    String tx = randomHex() + "_" + uid + "_" + System.currentTimeMillis();
                    String r = httpGet(BASE + "/app/api/ad/reward/query?transId=" +
                            URLEncoder.encode(tx, "UTF-8") + "&t=" + epochSec(), token);
                    long code = topCode(r);
                    codes.add((int) code);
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
                        codes.add((int) code);
                        Log.i(TAG, "query#" + n + " retry transId=" + tx + " code=" + code);
                    }
                    if (code == 4006) {
                        retry4006++;
                        if (retry4006 > MAX_4006_RETRY) {
                            say(ctx, status, "连续冷却(4006)超过 " + MAX_4006_RETRY + " 次，停止等待");
                            return;
                        }
                        say(ctx, status, "上报#" + n + " 仍在冷却(4006)，按服务端时间再等");
                        p = httpGet(BASE + "/app/api/ad/reward/progress?t=" + epochSec(), token);
                        long cu = dataLong(dataObj(p), "cooldown_until");
                        if (cu > epochSec()) {
                            sleepUntilCooldown(ctx, status, cu);
                        } else {
                            Thread.sleep(2000);
                        }
                        n--;
                        continue;
                    }
                    retry4006 = 0;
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
                    finalCompleted = cc > 0 ? (int) cc : finalCompleted;
                    finalLimit = dl > 0 ? (int) dl : finalLimit;
                    say(ctx, status, "上报#" + n + " code=" + code + " → 进度 " + cc + "/" + dl);
                    if (cc >= dl && dl > 0) {
                        finalOk = true;
                        say(ctx, status, "今日奖励已全部到账（全天畅读解锁）");
                        if (bindCfg) markDone(ctx);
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
        String today = new SimpleDateFormat("yyyy-MM-dd", Locale.US).format(new Date());
        ctx.getSharedPreferences(HelperPlugin.PREF, Context.MODE_PRIVATE)
                .edit().putString(HelperPlugin.KEY_LAST, today).commit();
    }

    static void notifyDone(Context ctx, String title, String text) {
        try {
            NotificationManager nm = (NotificationManager) ctx.getSystemService(Context.NOTIFICATION_SERVICE);
            if (nm == null) return;
            if (Build.VERSION.SDK_INT >= 26) {
                NotificationChannel ch = new NotificationChannel(
                        CH_DONE, "奖励到账通知", NotificationManager.IMPORTANCE_DEFAULT);
                nm.createNotificationChannel(ch);
            }
            int iconRes = ctx.getResources().getIdentifier(
                    "ic_launcher_foreground", "drawable", ctx.getPackageName());
            if (iconRes == 0) iconRes = android.R.drawable.ic_popup_reminder;
            Notification.Builder b = Build.VERSION.SDK_INT >= 26
                    ? new Notification.Builder(ctx, CH_DONE)
                    : new Notification.Builder(ctx);
            Notification n = b.setSmallIcon(iconRes)
                    .setContentTitle(title)
                    .setContentText(text)
                    .setAutoCancel(true)
                    .build();
            nm.notify(NOTIF_DONE_ID, n);
        } catch (Exception ignored) { }
    }

    static String randomHex() {
        ThreadLocalRandom r = ThreadLocalRandom.current();
        StringBuilder sb = new StringBuilder(32);
        for (int i = 0; i < 32; i++) sb.append("0123456789abcdef".charAt(r.nextInt(16)));
        return sb.toString();
    }

    /** 等到 cooldown_until（unix 秒）再加 1s 缓冲；已到期则立刻返回。服务端期内 query 为 4006。 */
    static void sleepUntilCooldown(Context ctx, TextView status, long cooldownUntil) throws InterruptedException {
        if (cooldownUntil <= 0) return;
        long now = epochSec();
        if (cooldownUntil <= now) return;
        // 安全护栏：单次等待上限 300s，避免系统时间跳变导致永久挂起
        long wait = Math.min(300L, cooldownUntil - now + 1);
        say(ctx, status, "冷却 " + wait + "s（等到服务端 cooldown_until）");
        Thread.sleep(wait * 1000L);
    }

    static long epochSec() { return System.currentTimeMillis() / 1000L; }

    static void bg(Runnable r) { HelperPlugin.runOffMain(r); }

    static void say(Context ctx, TextView status, String text) {
        String tag = ACCOUNT_TAG.get();
        String line = (tag != null && !tag.isEmpty()) ? ("[" + tag + "] " + text) : text;
        if (status != null) {
            HelperPlugin.MAIN.post(new AppendStatus(status, line));
        }
        Log.i(TAG, line);
        HelperPlugin.emitStatus(line);
    }
}
