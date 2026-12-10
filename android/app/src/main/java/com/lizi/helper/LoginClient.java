package com.lizi.helper;

import android.content.Context;
import android.content.SharedPreferences;
import android.util.Log;

import org.json.JSONObject;

import java.io.BufferedReader;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;

/**
 * 账密换 JWT。契约见 research/login-probe.md（observed）：
 * POST https://mh.lizimh.net/app/api/user/login
 * JSON {"email","pwd"}，UA Dart/3.5 (dart:io)，成功 code=201、token 在 data.token。
 */
public class LoginClient {

    static final String TAG = "LiziHelper";
    static final String LOGIN_URL = "https://mh.lizimh.net/app/api/user/login";
    static final String UA = "Dart/3.5 (dart:io)";

    public static final class Result {
        public final boolean ok;
        public final boolean captcha;
        public final String token;
        public final String userId;
        public final String message;
        public final long code;

        Result(boolean ok, boolean captcha, String token, String userId, String message, long code) {
            this.ok = ok;
            this.captcha = captcha;
            this.token = token;
            this.userId = userId;
            this.message = message;
            this.code = code;
        }
    }

    public static Result login(String email, String pwd) {
        if (email == null || email.trim().isEmpty() || pwd == null || pwd.isEmpty()) {
            return new Result(false, false, "", "", "请填写账号和密码", -1);
        }
        email = email.trim();
        try {
            JSONObject body = new JSONObject();
            body.put("email", email);
            body.put("pwd", pwd);
            String raw = httpPost(LOGIN_URL, body.toString());
            JSONObject o;
            try {
                o = new JSONObject(raw);
            } catch (Exception parse) {
                if (raw != null && raw.contains("1010")) {
                    return new Result(false, false, "", "", "被 Cloudflare 拦截（缺 UA）", -1);
                }
                return new Result(false, false, "", "", "登录响应不是 JSON", -1);
            }
            long code = o.optLong("code", -1);
            String msg = o.optString("msg", "");
            JSONObject data = o.optJSONObject("data");
            boolean captcha = o.has("captcha_id")
                    || o.has("captcha_type")
                    || (data != null && (data.has("captcha_id") || data.has("captcha_type")));
            if (captcha) {
                return new Result(false, true, "", "", "需要验证码，当前版本不支持", code);
            }
            String token = "";
            String userId = "";
            if (data != null) {
                token = data.optString("token", "");
                if (data.has("id") && !data.isNull("id")) {
                    userId = String.valueOf(data.get("id"));
                }
            }
            if ((code == 201 || code == 200) && token.startsWith("eyJ")) {
                if (userId.isEmpty()) {
                    userId = RewardService.parseJwtUserId(token);
                }
                Log.i(TAG, "login ok userId=" + userId + " code=" + code);
                return new Result(true, false, token, userId, msg.isEmpty() ? "登录成功" : msg, code);
            }
            if (msg.isEmpty()) msg = "登录失败 code=" + code;
            Log.i(TAG, "login fail code=" + code + " msg=" + msg);
            return new Result(false, false, "", "", msg, code);
        } catch (Exception e) {
            Log.i(TAG, "login error " + e.getMessage());
            return new Result(false, false, "", "", "网络失败: " + e.getMessage(), -1);
        }
    }

    /** 用 SP 里的账密重登，成功则写回 jwt。闹钟 FGS / 当前号查询用。 */
    public static Result refresh(Context ctx) {
        SharedPreferences sp = ctx.getSharedPreferences(HelperPlugin.PREF, Context.MODE_PRIVATE);
        String email = sp.getString(HelperPlugin.KEY_ACCOUNT, "");
        String pwd = sp.getString(HelperPlugin.KEY_PASSWORD, "");
        return refresh(ctx, email, pwd, true);
    }

    /**
     * 用本次调用的账密重登。并发领取时 bindCfg=false，避免两路互相覆盖全局 cfg。
     */
    public static Result refresh(Context ctx, String email, String pwd, boolean bindCfg) {
        Result r = login(email, pwd);
        if (r.ok && bindCfg) {
            ctx.getSharedPreferences(HelperPlugin.PREF, Context.MODE_PRIVATE).edit()
                    .putString(HelperPlugin.KEY_JWT, r.token)
                    .putString(HelperPlugin.KEY_ACCOUNT, email == null ? "" : email)
                    .putString(HelperPlugin.KEY_PASSWORD, pwd == null ? "" : pwd)
                    .commit();
        }
        return r;
    }

    static String httpPost(String url, String jsonBody) throws Exception {
        HttpURLConnection c = null;
        try {
            c = (HttpURLConnection) new URL(url).openConnection();
            c.setRequestMethod("POST");
            c.setDoOutput(true);
            c.setInstanceFollowRedirects(false);
            c.setConnectTimeout(15000);
            c.setReadTimeout(15000);
            c.setRequestProperty("Content-Type", "application/json; charset=UTF-8");
            c.setRequestProperty("Accept", "application/json");
            c.setRequestProperty("user-agent", UA);
            try (OutputStream os = c.getOutputStream()) {
                os.write(jsonBody.getBytes("UTF-8"));
                os.flush();
            }
            int http = c.getResponseCode();
            InputStream in = http >= 400 ? c.getErrorStream() : c.getInputStream();
            if (in == null) {
                return "{\"code\":" + http + ",\"msg\":\"HTTP " + http + " 空响应\"}";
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
}
