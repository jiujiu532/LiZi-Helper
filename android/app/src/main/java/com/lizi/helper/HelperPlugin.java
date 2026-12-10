package com.lizi.helper;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.util.Log;

import java.util.Calendar;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Dart ↔ Java 桥。协议全部留在 LoginClient / RewardService（协议冻结），本类只做转发与线程/闹钟编排：
 * - MethodChannel "lizi/helper"：loginAndClaim / queryProgress / readLegacyCfg /
 *   cancelLegacyAlarm / scheduleDaily / scheduleInterval / cancelSchedule /
 *   canScheduleExact / openExactAlarmSettings / ensureScheduleSynced / getScheduleStatus
 * - EventChannel "lizi/claimEvents"：RewardService 状态行（主线程回 Dart）
 */
public class HelperPlugin {

    // 与旧版 MainActivity 完全相同的存储键（RewardService / LoginClient 依赖这些常量）
    static final String PREF = "cfg";
    static final String KEY_JWT = "jwt";
    static final String KEY_LAST = "last_date";
    static final String KEY_ACCOUNT = "account";
    static final String KEY_PASSWORD = "password";
    /** 当前 cfg 对应的 Dart 账号 id，闹钟日志前缀用，不是邮箱。 */
    static final String KEY_ACCOUNT_ID = "account_id";
    static final String EXTRA_ACCOUNT_ID = "accountId";

    static final String METHOD_CHANNEL = "lizi/helper";
    static final String EVENT_CHANNEL = "lizi/claimEvents";
    static final String LEGACY_ALARM_ACTION = "com.lizi.helper.ALARM";
    static final int LEGACY_ALARM_REQUEST_CODE = 1001;

    /** 方案 B 新闹钟（不要复用 1001） */
    static final String SCHEDULE_ACTION = "com.lizi.helper.SCHEDULE";
    static final int SCHEDULE_REQUEST_CODE = 2001;
    static final String SCHED_PREF = "sched";
    static final String SCHED_ENABLED = "enabled";
    static final String SCHED_MODE = "mode";
    static final String SCHED_HOUR = "hour";
    static final String SCHED_MINUTE = "minute";
    static final String SCHED_INTERVAL = "intervalMinutes";
    static final String SCHED_NEXT_MS = "nextTriggerMs";
    static final String MODE_DAILY = "daily";
    static final String MODE_INTERVAL = "interval";
    static final int MIN_INTERVAL_MINUTES = 30;
    static final String TAG = "LiziHelper";

    static final Handler MAIN = new Handler(Looper.getMainLooper());

    /** 闲时 30 秒自动回收全部线程，零常驻线程栈开销，峰值支撑 20 路并发 + 查询/闹钟。 */
    private static final ThreadPoolExecutor WORKER_POOL = createPool();

    private static ThreadPoolExecutor createPool() {
        ThreadPoolExecutor pool = new ThreadPoolExecutor(
                24, 24, 30L, TimeUnit.SECONDS,
                new LinkedBlockingQueue<>(),
                r -> {
                    Thread t = new Thread(r, "lizi-worker");
                    t.setDaemon(true);
                    return t;
                });
        pool.allowCoreThreadTimeOut(true);
        return pool;
    }

    static volatile EventChannel.EventSink sink;

    /** RewardService 每行状态同时推给 Dart（无监听时丢弃） */
    static void emitStatus(String text) {
        if (text == null) return;
        MAIN.post(new EmitStatus(text));
    }

    static final class EmitStatus implements Runnable {
        final String text;
        EmitStatus(String t) { this.text = t; }
        @Override
        public void run() {
            EventChannel.EventSink s = sink;
            if (s != null) s.success(text);
        }
    }

    public static void register(BinaryMessenger messenger, Context ctx) {
        final Context app = ctx.getApplicationContext();
        new MethodChannel(messenger, METHOD_CHANNEL).setMethodCallHandler(
                new MethodHandler(app));
        new EventChannel(messenger, EVENT_CHANNEL).setStreamHandler(new EventChannel.StreamHandler() {
            @Override
            public void onListen(Object args, EventChannel.EventSink events) {
                sink = events;
            }
            @Override
            public void onCancel(Object args) {
                sink = null;
            }
        });
    }

    static final class MethodHandler implements MethodChannel.MethodCallHandler {
        final Context ctx;

        MethodHandler(Context c) { this.ctx = c; }

        @Override
        public void onMethodCall(MethodCall call, final MethodChannel.Result result) {
            try {
                if ("loginAndClaim".equals(call.method)) {
                    final String email = call.argument("email");
                    final String pwd = call.argument("pwd");
                    final String jwt = call.argument("jwt");
                    final String accountId = call.argument("accountId");
                    Boolean bindArg = call.argument("bindCfg");
                    final boolean bindCfg = bindArg == null || bindArg.booleanValue();
                    if (email == null || email.trim().isEmpty() || pwd == null || pwd.isEmpty()) {
                        result.error("INVALID_ARGS", "请填写账号和密码", null);
                        return;
                    }
                    runOffMain(new LoginAndClaimTask(ctx, email.trim(), pwd,
                            jwt == null ? "" : jwt,
                            accountId == null ? "" : accountId,
                            bindCfg, result));
                } else if ("queryProgress".equals(call.method)) {
                    final String jwt = call.argument("jwt");
                    if (jwt == null || !jwt.startsWith("eyJ")) {
                        result.error("INVALID_ARGS", "JWT 缺失或无效", null);
                        return;
                    }
                    final String email = call.argument("email");
                    final String pwd = call.argument("pwd");
                    final String accountId = call.argument("accountId");
                    Boolean bindArg = call.argument("bindCfg");
                    final boolean bindCfg = bindArg == null || bindArg.booleanValue();
                    runOffMain(new QueryProgressTask(
                            ctx, jwt,
                            email == null ? "" : email,
                            pwd == null ? "" : pwd,
                            accountId == null ? "" : accountId,
                            bindCfg, result));
                } else if ("readLegacyCfg".equals(call.method)) {
                    result.success(readCfg(ctx));
                } else if ("cancelLegacyAlarm".equals(call.method)) {
                    result.success(cancelLegacyAlarm(ctx));
                } else if ("scheduleDaily".equals(call.method)) {
                    int hour = intArg(call, "hour", -1);
                    int minute = intArg(call, "minute", -1);
                    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
                        result.error("INVALID_ARGS", "小时或分钟无效", null);
                        return;
                    }
                    runOffMain(() -> {
                        try {
                            replyMain(result, scheduleDaily(ctx, hour, minute));
                        } catch (Exception e) {
                            replyMainError(result, "HELPER_ERROR", String.valueOf(e.getMessage()));
                        }
                    });
                } else if ("scheduleInterval".equals(call.method)) {
                    int minutes = intArg(call, "minutes", -1);
                    if (minutes < MIN_INTERVAL_MINUTES) {
                        result.error("INVALID_ARGS", "间隔不能低于 30 分钟", null);
                        return;
                    }
                    runOffMain(() -> {
                        try {
                            replyMain(result, scheduleInterval(ctx, minutes));
                        } catch (Exception e) {
                            replyMainError(result, "HELPER_ERROR", String.valueOf(e.getMessage()));
                        }
                    });
                } else if ("cancelSchedule".equals(call.method)) {
                    runOffMain(() -> {
                        try {
                            Map<String, Object> m = new HashMap<>();
                            m.put("ok", Boolean.valueOf(cancelSchedule(ctx)));
                            replyMain(result, m);
                        } catch (Exception e) {
                            replyMainError(result, "HELPER_ERROR", String.valueOf(e.getMessage()));
                        }
                    });
                } else if ("canScheduleExact".equals(call.method)) {
                    runOffMain(() -> {
                        try {
                            Map<String, Object> m = new HashMap<>();
                            m.put("ok", Boolean.valueOf(canScheduleExact(ctx)));
                            replyMain(result, m);
                        } catch (Exception e) {
                            replyMainError(result, "HELPER_ERROR", String.valueOf(e.getMessage()));
                        }
                    });
                } else if ("openExactAlarmSettings".equals(call.method)) {
                    openExactAlarmSettings(ctx);
                    result.success(null);
                } else if ("ensureScheduleSynced".equals(call.method)) {
                    final boolean enabled = Boolean.TRUE.equals(call.argument("enabled"));
                    final String mode = call.argument("mode") instanceof String
                            ? (String) call.argument("mode") : MODE_DAILY;
                    final int hour = intArg(call, "hour", 9);
                    final int minute = intArg(call, "minute", 5);
                    final int intervalMinutes = intArg(call, "intervalMinutes", MIN_INTERVAL_MINUTES);
                    runOffMain(() -> {
                        try {
                            replyMain(result, ensureScheduleSynced(
                                    ctx, enabled, mode, hour, minute, intervalMinutes));
                        } catch (Exception e) {
                            replyMainError(result, "HELPER_ERROR", String.valueOf(e.getMessage()));
                        }
                    });
                } else if ("getScheduleStatus".equals(call.method)) {
                    runOffMain(() -> {
                        try {
                            replyMain(result, getScheduleStatus(ctx));
                        } catch (Exception e) {
                            replyMainError(result, "HELPER_ERROR", String.valueOf(e.getMessage()));
                        }
                    });
                } else if ("getDisplayRate".equals(call.method)) {
                    HighRefreshRateController ctrl = HighRefreshRateController.getActive();
                    if (ctrl != null) {
                        result.success(ctrl.statusMap());
                    } else {
                        Map<String, Object> fallback = new HashMap<>();
                        fallback.put("current", 60.0);
                        fallback.put("maximum", 60.0);
                        fallback.put("requested", 0.0);
                        fallback.put("surfaceSubmitted", false);
                        fallback.put("highRefreshEnabled", HighRefreshRateController.isHighRefreshEnabled(ctx));
                        HighRefreshRateController.putAnimationScales(ctx, fallback);
                        result.success(fallback);
                    }
                } else if ("setHighRefreshRate".equals(call.method)) {
                    Boolean enabledArg = call.argument("enabled");
                    boolean enabled = enabledArg == null || enabledArg.booleanValue();
                    HighRefreshRateController.setHighRefreshEnabled(ctx, enabled);
                    HighRefreshRateController ctrl = HighRefreshRateController.getActive();
                    result.success(ctrl != null ? ctrl.statusMap() : null);
                } else {
                    result.notImplemented();
                }
            } catch (Exception e) {
                result.error("HELPER_ERROR", String.valueOf(e.getMessage()), null);
            }
        }
    }

    static void runOffMain(final Runnable work) {
        WORKER_POOL.execute(() -> {
            try {
                work.run();
            } catch (Exception e) {
                Log.e(TAG, "worker", e);
            }
        });
    }

    /** 读旧版 cfg（不含完整 JWT 以外的敏感字段不出 App；JWT 原样交给 Dart 侧内存使用） */
    static Map<String, Object> readCfg(Context ctx) {
        SharedPreferences sp = ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE);
        Map<String, Object> m = new HashMap<>();
        m.put("account", sp.getString(KEY_ACCOUNT, ""));
        m.put("password", sp.getString(KEY_PASSWORD, ""));
        m.put("jwt", sp.getString(KEY_JWT, ""));
        m.put("last_date", sp.getString(KEY_LAST, ""));
        return m;
    }

    /** 取消旧版留下的 09:05 闹钟（PendingIntent requestCode 1001）。返回是否确实存在过。 */
    static boolean cancelLegacyAlarm(Context ctx) {
        try {
            AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
            Intent i = new Intent(ctx, BootReceiver.class).setAction(LEGACY_ALARM_ACTION);
            PendingIntent pi = PendingIntent.getBroadcast(ctx, LEGACY_ALARM_REQUEST_CODE, i,
                    PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
            if (pi == null) return false;
            if (am != null) am.cancel(pi);
            pi.cancel();
            return true;
        } catch (Exception e) {
            return false;
        }
    }

    static int intArg(MethodCall call, String key, int def) {
        Object v = call.argument(key);
        if (v instanceof Number) return ((Number) v).intValue();
        if (v instanceof String) {
            try {
                return Integer.parseInt((String) v);
            } catch (Exception e) {
                return def;
            }
        }
        return def;
    }

    static SharedPreferences schedPref(Context ctx) {
        return ctx.getSharedPreferences(SCHED_PREF, Context.MODE_PRIVATE);
    }

    static boolean isScheduleEnabled(Context ctx) {
        return schedPref(ctx).getBoolean(SCHED_ENABLED, false);
    }

    static boolean hasPendingSchedulePi(Context ctx) {
        try {
            Intent i = new Intent(ctx, BootReceiver.class).setAction(SCHEDULE_ACTION);
            PendingIntent pi = PendingIntent.getBroadcast(ctx, SCHEDULE_REQUEST_CODE, i,
                    PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
            return pi != null;
        } catch (Exception e) {
            return false;
        }
    }

    /**
     * 每天 HH:MM 一次性 RTC_WAKEUP。写 sched 并注册闹钟，立刻不领奖。
     * 无精确权限时降级 inexact，返回 {ok:true, exact:false, nextTriggerMs:...}。
     */
    static Map<String, Object> scheduleDaily(Context ctx, int hour, int minute) {
        long when = nextDailyMillis(hour, minute, false);
        schedPref(ctx).edit()
                .putBoolean(SCHED_ENABLED, true)
                .putString(SCHED_MODE, MODE_DAILY)
                .putInt(SCHED_HOUR, hour)
                .putInt(SCHED_MINUTE, minute)
                .putLong(SCHED_NEXT_MS, when)
                .commit();
        boolean exact = setWakeupAlarm(ctx, when);
        Log.i(TAG, "scheduleDaily " + hour + ":" + minute + " when=" + when + " exact=" + exact);
        return scheduleResult(exact, when);
    }

    /**
     * 每隔 N 分钟（N≥30）一次性闹钟，响后由 BootReceiver 再排。立刻不领奖。
     */
    static Map<String, Object> scheduleInterval(Context ctx, int minutes) {
        long when = nextIntervalMillis(minutes);
        schedPref(ctx).edit()
                .putBoolean(SCHED_ENABLED, true)
                .putString(SCHED_MODE, MODE_INTERVAL)
                .putInt(SCHED_INTERVAL, minutes)
                .putLong(SCHED_NEXT_MS, when)
                .commit();
        boolean exact = setWakeupAlarm(ctx, when);
        Log.i(TAG, "scheduleInterval every " + minutes + "m when=" + when + " exact=" + exact);
        return scheduleResult(exact, when);
    }

    /**
     * App 启动对账：若本地配置已开启定时，但覆盖安装/系统清理导致 PendingIntent 丢失或过期，
     * 则自动补注册系统闹钟（不立刻领奖）。
     */
    static Map<String, Object> ensureScheduleSynced(
            Context ctx, boolean enabled, String mode, int hour, int minute, int intervalMinutes) {
        if (!enabled) {
            if (isScheduleEnabled(ctx) || hasPendingSchedulePi(ctx)) {
                cancelSchedule(ctx);
            }
            Map<String, Object> out = new HashMap<>();
            out.put("ok", Boolean.TRUE);
            out.put("enabled", Boolean.FALSE);
            out.put("reregistered", Boolean.FALSE);
            return out;
        }
        String normMode = MODE_INTERVAL.equals(mode) ? MODE_INTERVAL : MODE_DAILY;
        int clampedHour = Math.max(0, Math.min(23, hour));
        int clampedMin = Math.max(0, Math.min(59, minute));
        int clampedInterval = Math.max(MIN_INTERVAL_MINUTES, intervalMinutes);

        SharedPreferences sp = schedPref(ctx);
        boolean samePrefs = sp.getBoolean(SCHED_ENABLED, false)
                && normMode.equals(sp.getString(SCHED_MODE, MODE_DAILY))
                && (MODE_INTERVAL.equals(normMode)
                    ? sp.getInt(SCHED_INTERVAL, MIN_INTERVAL_MINUTES) == clampedInterval
                    : (sp.getInt(SCHED_HOUR, -1) == clampedHour
                        && sp.getInt(SCHED_MINUTE, -1) == clampedMin));
        long storedNext = sp.getLong(SCHED_NEXT_MS, 0L);
        boolean alarmAlive = hasPendingSchedulePi(ctx) && storedNext > System.currentTimeMillis();

        if (samePrefs && alarmAlive) {
            Map<String, Object> out = scheduleResult(canScheduleExact(ctx), storedNext);
            out.put("reregistered", Boolean.FALSE);
            return out;
        }

        Map<String, Object> res = MODE_INTERVAL.equals(normMode)
                ? scheduleInterval(ctx, clampedInterval)
                : scheduleDaily(ctx, clampedHour, clampedMin);
        res.put("reregistered", Boolean.TRUE);
        Log.i(TAG, "ensureScheduleSynced restored alarm mode=" + normMode);
        return res;
    }

    static Map<String, Object> getScheduleStatus(Context ctx) {
        SharedPreferences sp = schedPref(ctx);
        Map<String, Object> m = new HashMap<>();
        m.put("enabled", Boolean.valueOf(sp.getBoolean(SCHED_ENABLED, false)));
        m.put("hasAlarm", Boolean.valueOf(hasPendingSchedulePi(ctx)));
        m.put("exact", Boolean.valueOf(canScheduleExact(ctx)));
        m.put("mode", sp.getString(SCHED_MODE, MODE_DAILY));
        m.put("hour", Integer.valueOf(sp.getInt(SCHED_HOUR, 9)));
        m.put("minute", Integer.valueOf(sp.getInt(SCHED_MINUTE, 5)));
        m.put("intervalMinutes", Integer.valueOf(sp.getInt(SCHED_INTERVAL, MIN_INTERVAL_MINUTES)));
        m.put("nextTriggerMs", Long.valueOf(sp.getLong(SCHED_NEXT_MS, 0L)));
        return m;
    }

    static Map<String, Object> scheduleResult(boolean exact, long nextTriggerMs) {
        Map<String, Object> m = new HashMap<>();
        m.put("ok", Boolean.TRUE);
        m.put("exact", Boolean.valueOf(exact));
        m.put("nextTriggerMs", Long.valueOf(nextTriggerMs));
        return m;
    }

    static boolean cancelSchedule(Context ctx) {
        schedPref(ctx).edit()
                .putBoolean(SCHED_ENABLED, false)
                .putLong(SCHED_NEXT_MS, 0L)
                .commit();
        cancelSchedulePi(ctx);
        Log.i(TAG, "cancelSchedule");
        return true;
    }

    static boolean canScheduleExact(Context ctx) {
        if (Build.VERSION.SDK_INT < 31) return true;
        AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
        if (am == null) return false;
        return am.canScheduleExactAlarms();
    }

    static void openExactAlarmSettings(Context ctx) {
        if (Build.VERSION.SDK_INT < 31) return;
        Intent i = new Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM);
        i.setData(Uri.fromParts("package", ctx.getPackageName(), null));
        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        ctx.startActivity(i);
    }

    /** 开机/更新/校时：仅当用户已开启定时时重注册，不立刻领奖。 */
    static void onBoot(Context ctx) {
        if (!isScheduleEnabled(ctx)) {
            Log.i(TAG, "boot/sync: schedule off, skip");
            return;
        }
        reregisterFromPrefs(ctx, false);
    }

    /** 闹钟响：先排下一次闹钟（防丢失），再起 FGS 领取全部账号。 */
    static void onScheduleAlarm(Context ctx) {
        if (isScheduleEnabled(ctx)) {
            reregisterFromPrefs(ctx, true);
        }
        startRewardService(ctx);
    }

    static void startRewardService(Context ctx) {
        try {
            Intent s = new Intent(ctx, RewardService.class);
            String accountId = ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE)
                    .getString(KEY_ACCOUNT_ID, "");
            if (accountId != null && !accountId.isEmpty()) {
                s.putExtra(EXTRA_ACCOUNT_ID, accountId);
            }
            if (Build.VERSION.SDK_INT >= 26) {
                ctx.startForegroundService(s);
            } else {
                ctx.startService(s);
            }
        } catch (Exception e) {
            Log.e(TAG, "start RewardService failed: " + e.getClass().getSimpleName() + " " + e.getMessage());
        }
    }

    /**
     * @param afterFire true 表示刚响过：每日钟点排下一天，避免 inexact 提前几分钟又排回今天。
     */
    static void reregisterFromPrefs(Context ctx, boolean afterFire) {
        SharedPreferences sp = schedPref(ctx);
        if (!sp.getBoolean(SCHED_ENABLED, false)) return;
        String mode = sp.getString(SCHED_MODE, MODE_DAILY);
        long when;
        if (MODE_INTERVAL.equals(mode)) {
            int minutes = sp.getInt(SCHED_INTERVAL, MIN_INTERVAL_MINUTES);
            if (minutes < MIN_INTERVAL_MINUTES) minutes = MIN_INTERVAL_MINUTES;
            when = nextIntervalMillis(minutes);
        } else {
            int hour = sp.getInt(SCHED_HOUR, 9);
            int minute = sp.getInt(SCHED_MINUTE, 5);
            when = nextDailyMillis(hour, minute, afterFire);
        }
        sp.edit().putLong(SCHED_NEXT_MS, when).commit();
        boolean exact = setWakeupAlarm(ctx, when);
        Log.i(TAG, "reregister mode=" + mode + " when=" + when
                + " afterFire=" + afterFire + " exact=" + exact);
    }

    static long nextDailyMillis(int hour, int minute, boolean afterFire) {
        Calendar cal = Calendar.getInstance();
        cal.set(Calendar.HOUR_OF_DAY, hour);
        cal.set(Calendar.MINUTE, minute);
        cal.set(Calendar.SECOND, 0);
        cal.set(Calendar.MILLISECOND, 0);
        long now = System.currentTimeMillis();
        long slack = afterFire ? 120000L : 0L;
        if (cal.getTimeInMillis() <= now + slack) {
            cal.add(Calendar.DAY_OF_MONTH, 1);
        }
        return cal.getTimeInMillis();
    }

    static long nextIntervalMillis(int minutes) {
        return System.currentTimeMillis() + minutes * 60L * 1000L;
    }

    /**
     * 有精确权限用 setExactAndAllowWhileIdle（target 12+ 后台起 FGS 豁免）。
     * 否则 setAndAllowWhileIdle，不抛，让 Dart 用 exact=false 提示。
     */
    static boolean setWakeupAlarm(Context ctx, long whenMs) {
        AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
        if (am == null) throw new IllegalStateException("AlarmManager 不可用");
        PendingIntent pi = schedulePi(ctx);
        boolean exact = canScheduleExact(ctx);
        try {
            if (exact) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, whenMs, pi);
                return true;
            }
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, whenMs, pi);
            return false;
        } catch (SecurityException se) {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, whenMs, pi);
            Log.i(TAG, "exact alarm denied, fallback inexact");
            return false;
        }
    }

    static PendingIntent schedulePi(Context ctx) {
        Intent i = new Intent(ctx, BootReceiver.class).setAction(SCHEDULE_ACTION);
        return PendingIntent.getBroadcast(ctx, SCHEDULE_REQUEST_CODE, i,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    static void cancelSchedulePi(Context ctx) {
        try {
            AlarmManager am = (AlarmManager) ctx.getSystemService(Context.ALARM_SERVICE);
            Intent i = new Intent(ctx, BootReceiver.class).setAction(SCHEDULE_ACTION);
            PendingIntent pi = PendingIntent.getBroadcast(ctx, SCHEDULE_REQUEST_CODE, i,
                    PendingIntent.FLAG_NO_CREATE | PendingIntent.FLAG_IMMUTABLE);
            if (pi == null) return;
            if (am != null) am.cancel(pi);
            pi.cancel();
        } catch (Exception e) {
            Log.i(TAG, "cancelSchedulePi: " + e.getMessage());
        }
    }

    static void replyMain(final MethodChannel.Result result, final Map<String, Object> value) {
        MAIN.post(new ReplyOk(result, value));
    }

    static void replyMainError(final MethodChannel.Result result, final String code, final String message) {
        MAIN.post(new ReplyError(result, code, message));
    }

    static final class ReplyOk implements Runnable {
        final MethodChannel.Result result;
        final Map<String, Object> value;
        ReplyOk(MethodChannel.Result r, Map<String, Object> v) { this.result = r; this.value = v; }
        @Override
        public void run() { result.success(value); }
    }

    static final class ReplyError implements Runnable {
        final MethodChannel.Result result;
        final String code;
        final String message;
        ReplyError(MethodChannel.Result r, String c, String m) {
            this.result = r; this.code = c; this.message = m;
        }
        @Override
        public void run() { result.error(code, message, null); }
    }

    static void emitTagged(String accountId, String text) {
        if (text == null) return;
        if (accountId != null && !accountId.isEmpty()) {
            emitStatus("[" + accountId + "] " + text);
        } else {
            emitStatus(text);
        }
    }

    /**
     * 登录并领取：有合规 jwt 直接用；否则账密登录。结果（含最终 jwt/userId）回 Dart。
     * bindCfg=true 时写全局 cfg（当前号 / 闹钟）；并发路传 false。
     */
    static final class LoginAndClaimTask implements Runnable {
        final Context ctx;
        final String email;
        final String pwd;
        final String jwtIn;
        final String accountId;
        final boolean bindCfg;
        final MethodChannel.Result result;

        LoginAndClaimTask(Context ctx, String email, String pwd, String jwtIn,
                String accountId, boolean bindCfg, MethodChannel.Result result) {
            this.ctx = ctx.getApplicationContext();
            this.email = email;
            this.pwd = pwd;
            this.jwtIn = jwtIn;
            this.accountId = accountId == null ? "" : accountId;
            this.bindCfg = bindCfg;
            this.result = result;
        }

        @Override
        public void run() {
            RewardService.ACCOUNT_TAG.set(accountId);
            try {
                String jwt = jwtIn;
                if (jwt == null || !jwt.startsWith("eyJ")) {
                    emitTagged(accountId, "登录中…");
                    LoginClient.Result r = LoginClient.login(email, pwd);
                    if (!r.ok) {
                        emitTagged(accountId, "登录失败: " + r.message);
                        replyMainError(result, "LOGIN_FAILED", r.message);
                        return;
                    }
                    jwt = r.token;
                    emitTagged(accountId, "登录成功 userId=" + r.userId);
                }
                if (bindCfg) {
                    ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit()
                            .putString(KEY_JWT, jwt)
                            .putString(KEY_ACCOUNT, email)
                            .putString(KEY_PASSWORD, pwd)
                            .putString(KEY_ACCOUNT_ID, accountId)
                            .commit();
                }
                String userId = RewardService.parseJwtUserId(jwt);
                ClaimRun run = new ClaimRun(ctx, jwt, email, pwd, userId, accountId, bindCfg, result);
                run.run();
            } catch (Exception e) {
                replyMainError(result, "HELPER_ERROR", String.valueOf(e.getMessage()));
            } finally {
                RewardService.ACCOUNT_TAG.remove();
            }
        }
    }

    /** 串行执行完整领奖（含冷却等待），结束时回最终结果 Map */
    static final class ClaimRun implements Runnable {
        final Context ctx;
        final String jwt;
        final String email;
        final String pwd;
        final String userId;
        final String accountId;
        final boolean bindCfg;
        final MethodChannel.Result result;

        ClaimRun(Context ctx, String jwt, String email, String pwd, String userId,
                String accountId, boolean bindCfg, MethodChannel.Result result) {
            this.ctx = ctx.getApplicationContext();
            this.jwt = jwt;
            this.email = email;
            this.pwd = pwd;
            this.userId = userId;
            this.accountId = accountId;
            this.bindCfg = bindCfg;
            this.result = result;
        }

        @Override
        public void run() {
            RewardService.ClaimTask task = new RewardService.ClaimTask(
                    ctx, jwt, null, email, pwd, bindCfg);
            task.run();
            String outJwt = task.token != null && task.token.startsWith("eyJ") ? task.token : jwt;
            String outUid = RewardService.parseJwtUserId(outJwt);
            if (outUid.isEmpty()) outUid = userId;
            String finalState = readFinalProgress(outJwt);
            Map<String, Object> m = new HashMap<>();
            m.put("ok", true);
            m.put("jwt", outJwt);
            m.put("userId", outUid);
            m.put("email", email);
            m.put("accountId", accountId);
            m.put("finalStatus", finalState);
            replyMain(result, m);
        }

        String readFinalProgress(String token) {
            try {
                String p = RewardService.httpGet(RewardService.BASE
                        + "/app/api/ad/reward/progress?t=" + RewardService.epochSec(), token);
                long code = RewardService.topCode(p);
                if (code != 200 && code != 201) return "progress code=" + code;
                org.json.JSONObject data = RewardService.dataObj(p);
                return RewardService.dataLong(data, "completed_count") + "/"
                        + RewardService.dataLong(data, "daily_limit");
            } catch (Exception e) {
                return "progress 查询失败: " + e.getMessage();
            }
        }
    }

    /** 只查进度：progress 一次，401 时用本次账密重登，不读别人的全局 cfg。 */
    static final class QueryProgressTask implements Runnable {
        final Context ctx;
        final String jwt;
        final String email;
        final String pwd;
        final String accountId;
        final boolean bindCfg;
        final MethodChannel.Result result;

        QueryProgressTask(Context ctx, String jwt, String email, String pwd,
                String accountId, boolean bindCfg, MethodChannel.Result result) {
            this.ctx = ctx.getApplicationContext();
            this.jwt = jwt;
            this.email = email == null ? "" : email;
            this.pwd = pwd == null ? "" : pwd;
            this.accountId = accountId == null ? "" : accountId;
            this.bindCfg = bindCfg;
            this.result = result;
        }

        @Override
        public void run() {
            RewardService.ACCOUNT_TAG.set(accountId);
            try {
                if (bindCfg && !accountId.isEmpty()) {
                    ctx.getSharedPreferences(PREF, Context.MODE_PRIVATE).edit()
                            .putString(KEY_ACCOUNT_ID, accountId)
                            .commit();
                }
                String token = jwt;
                String p = RewardService.httpGet(RewardService.BASE
                        + "/app/api/ad/reward/progress?t=" + RewardService.epochSec(), token);
                long code = RewardService.topCode(p);
                if (code == 401) {
                    emitTagged(accountId, "JWT 失效，尝试重登…");
                    LoginClient.Result refreshed;
                    if (!email.isEmpty() && !pwd.isEmpty()) {
                        refreshed = LoginClient.refresh(ctx, email, pwd, bindCfg);
                    } else {
                        refreshed = LoginClient.refresh(ctx);
                    }
                    if (!refreshed.ok) {
                        emitTagged(accountId, "重登失败: " + refreshed.message);
                        replyMainError(result, "REFRESH_FAILED", refreshed.message);
                        return;
                    }
                    token = refreshed.token;
                    p = RewardService.httpGet(RewardService.BASE
                            + "/app/api/ad/reward/progress?t=" + RewardService.epochSec(), token);
                    code = RewardService.topCode(p);
                }
                org.json.JSONObject data = RewardService.dataObj(p);
                Map<String, Object> m = new HashMap<>();
                m.put("ok", Boolean.valueOf(code == 200 || code == 201 || code == 4006));
                m.put("code", Long.valueOf(code));
                m.put("completedCount", RewardService.dataLong(data, "completed_count"));
                m.put("dailyLimit", RewardService.dataLong(data, "daily_limit"));
                m.put("rewardDate", RewardService.dataStr(data, "reward_date"));
                m.put("cooldownUntil", RewardService.dataLong(data, "cooldown_until"));
                m.put("jwt", token);
                if (code == 200 || code == 201 || code == 4006) {
                    replyMain(result, m);
                    return;
                }
                replyMainError(result, "PROGRESS_FAILED", "progress code=" + code);
            } catch (Exception e) {
                replyMainError(result, "HELPER_ERROR", String.valueOf(e.getMessage()));
            } finally {
                RewardService.ACCOUNT_TAG.remove();
            }
        }
    }
}
