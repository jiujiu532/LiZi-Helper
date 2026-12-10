package com.lizi.helper;

import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.hardware.display.DisplayManager;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.util.Log;
import android.view.Display;
import android.view.Surface;
import android.view.SurfaceHolder;
import android.view.SurfaceView;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewTreeObserver;
import android.view.Window;
import android.view.WindowManager;

import java.lang.reflect.Method;
import java.util.HashMap;
import java.util.HashSet;
import java.util.Iterator;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.Set;

import io.flutter.embedding.android.FlutterImageView;
import io.flutter.embedding.android.FlutterSurfaceView;
import io.flutter.embedding.android.FlutterTextureView;
import io.flutter.embedding.android.FlutterView;

/**
 * 原生高刷新率控制器（60 / 90 / 120 / 144Hz 自动适配）。
 * 同步向 Window（preferredDisplayModeId / preferredRefreshRate）、
 * Flutter SurfaceView（Surface.setFrameRate，API 30+）与 Android 16 View.setRequestedFrameRate 投票，
 * 解决 HyperOS / MIUI / ColorOS 等系统默认把 Flutter 应用锁在 60Hz 的问题。
 */
final class HighRefreshRateController implements
        DisplayManager.DisplayListener,
        ViewTreeObserver.OnGlobalLayoutListener {

    private static final String TAG = "LiziDisplayRate";
    private static final String PREF_NAME = "lizi_display_rate";
    private static final String KEY_HIGH_REFRESH = "high_refresh_enabled";

    private static volatile HighRefreshRateController activeInstance;
    private static Method setRequestedFrameRateMethod;
    private static boolean reflectionChecked = false;

    private final Activity activity;
    private final DisplayManager displayManager;
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private final SharedPreferences prefs;
    private final Map<SurfaceView, SurfaceBinding> surfaces = new LinkedHashMap<>();
    private boolean active = false;
    private float currentRate = 60f;
    private float maxRate = 60f;
    private float requestedRate = 0f;
    private int requestedModeId = 0;
    private final Runnable reconcileTask = () -> {
        if (this.active) update();
    };

    HighRefreshRateController(Activity activity) {
        this.activity = activity;
        this.displayManager = (DisplayManager) activity.getSystemService(Context.DISPLAY_SERVICE);
        this.prefs = activity.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE);
    }

    static HighRefreshRateController getActive() {
        return activeInstance;
    }

    static boolean isHighRefreshEnabled(Context ctx) {
        return ctx.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
                .getBoolean(KEY_HIGH_REFRESH, true);
    }

    static void setHighRefreshEnabled(Context ctx, boolean enabled) {
        ctx.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
                .edit()
                .putBoolean(KEY_HIGH_REFRESH, enabled)
                .apply();
        HighRefreshRateController inst = activeInstance;
        if (inst != null) {
            inst.mainHandler.post(inst::refresh);
        }
    }

    void start() {
        activeInstance = this;
        if (active) {
            refresh();
            return;
        }
        active = true;
        if (displayManager != null) {
            displayManager.registerDisplayListener(this, mainHandler);
        }
        View decor = getDecorView();
        if (decor != null) {
            decor.getViewTreeObserver().addOnGlobalLayoutListener(this);
            update();
            decor.post(reconcileTask);
        }
    }

    void refresh() {
        if (!active) return;
        View decor = getDecorView();
        if (decor != null) {
            decor.removeCallbacks(reconcileTask);
            decor.post(reconcileTask);
        }
    }

    void stop() {
        if (activeInstance == this) {
            activeInstance = null;
        }
        if (!active) return;
        active = false;
        View decor = getDecorView();
        if (decor != null) {
            decor.removeCallbacks(reconcileTask);
            ViewTreeObserver vto = decor.getViewTreeObserver();
            if (vto.isAlive()) {
                vto.removeOnGlobalLayoutListener(this);
            }
        }
        if (displayManager != null) {
            displayManager.unregisterDisplayListener(this);
        }
        for (SurfaceBinding binding : surfaces.values()) {
            binding.close();
        }
        surfaces.clear();
    }

    Map<String, Object> statusMap() {
        Map<String, Object> out = new HashMap<>();
        boolean enabled = prefs.getBoolean(KEY_HIGH_REFRESH, true);
        boolean submitted = false;
        for (SurfaceBinding b : surfaces.values()) {
            if (b.isValid() && b.submittedRate > 0f) {
                submitted = true;
                break;
            }
        }
        out.put("current", (double) currentRate);
        out.put("maximum", (double) maxRate);
        out.put("requested", (double) requestedRate);
        out.put("surfaceSubmitted", submitted);
        out.put("highRefreshEnabled", enabled);
        putAnimationScales(activity, out);
        return out;
    }

    static void putAnimationScales(Context ctx, Map<String, Object> out) {
        double transition = 1.0;
        double animator = 1.0;
        double window = 1.0;
        try {
            transition = Settings.Global.getFloat(
                    ctx.getContentResolver(),
                    Settings.Global.TRANSITION_ANIMATION_SCALE,
                    1.0f);
        } catch (Throwable ignored) {}
        try {
            animator = Settings.Global.getFloat(
                    ctx.getContentResolver(),
                    Settings.Global.ANIMATOR_DURATION_SCALE,
                    1.0f);
        } catch (Throwable ignored) {}
        try {
            window = Settings.Global.getFloat(
                    ctx.getContentResolver(),
                    Settings.Global.WINDOW_ANIMATION_SCALE,
                    1.0f);
        } catch (Throwable ignored) {}
        out.put("transitionScale", transition);
        out.put("animatorScale", animator);
        out.put("windowScale", window);
    }

    private View getDecorView() {
        Window w = activity.getWindow();
        return w == null ? null : w.getDecorView();
    }

    @SuppressWarnings("deprecation")
    private Display currentDisplay() {
        if (Build.VERSION.SDK_INT >= 30) {
            Display d = activity.getDisplay();
            if (d != null) return d;
        }
        WindowManager wm = activity.getWindowManager();
        return wm == null ? null : wm.getDefaultDisplay();
    }

    private void update() {
        Display display = currentDisplay();
        if (display == null) return;
        Display.Mode current = display.getMode();
        if (current == null) return;

        currentRate = current.getRefreshRate();
        int curW = current.getPhysicalWidth();
        int curH = current.getPhysicalHeight();

        Display.Mode fastest = current;
        Display.Mode[] modes = display.getSupportedModes();
        if (modes != null) {
            for (Display.Mode m : modes) {
                if (m.getPhysicalWidth() == curW && m.getPhysicalHeight() == curH) {
                    if (m.getRefreshRate() > fastest.getRefreshRate() + 0.1f) {
                        fastest = m;
                    }
                }
            }
        }
        maxRate = fastest.getRefreshRate();

        boolean enabled = prefs.getBoolean(KEY_HIGH_REFRESH, true);
        int targetModeId = 0;
        float targetRate = 0f;
        if (enabled && maxRate > 61f) {
            targetRate = maxRate;
            // 同分辨率最高帧率 ModeId，确保 HyperOS/MIUI/ColorOS 切上 120Hz 而不降分辨率
            targetModeId = fastest.getModeId();
        }
        requestedModeId = targetModeId;
        requestedRate = targetRate;

        Window window = activity.getWindow();
        if (window != null) {
            WindowManager.LayoutParams attrs = window.getAttributes();
            if (attrs.preferredDisplayModeId != targetModeId
                    || Math.abs(attrs.preferredRefreshRate - targetRate) > 0.1f) {
                attrs.preferredDisplayModeId = targetModeId;
                attrs.preferredRefreshRate = targetRate;
                window.setAttributes(attrs);
            }
        }
        bindRenderingViews(targetRate, true);
    }

    private void bindRenderingViews(float rate, boolean forceRetry) {
        View decor = getDecorView();
        if (decor == null) return;
        Set<SurfaceView> liveSurfaces = new HashSet<>();
        visitViews(decor, rate, forceRetry, liveSurfaces);

        Iterator<Map.Entry<SurfaceView, SurfaceBinding>> it = surfaces.entrySet().iterator();
        while (it.hasNext()) {
            Map.Entry<SurfaceView, SurfaceBinding> entry = it.next();
            if (!liveSurfaces.contains(entry.getKey())) {
                entry.getValue().close();
                it.remove();
            }
        }
    }

    private void visitViews(View view, float rate, boolean forceRetry, Set<SurfaceView> liveSurfaces) {
        boolean isFlutterRenderer = (view instanceof FlutterView)
                || (view instanceof FlutterSurfaceView)
                || (view instanceof FlutterTextureView)
                || (view instanceof FlutterImageView);
        if (isFlutterRenderer && view.isAttachedToWindow()) {
            applyViewFrameRateIfSupported(view, rate);
            if (view instanceof SurfaceView) {
                SurfaceView sv = (SurfaceView) view;
                liveSurfaces.add(sv);
                SurfaceBinding binding = surfaces.get(sv);
                if (binding == null) {
                    binding = new SurfaceBinding(sv);
                    surfaces.put(sv, binding);
                }
                binding.applyRate(rate, forceRetry);
            }
        }
        if (view instanceof ViewGroup) {
            ViewGroup vg = (ViewGroup) view;
            for (int i = 0; i < vg.getChildCount(); i++) {
                visitViews(vg.getChildAt(i), rate, forceRetry, liveSurfaces);
            }
        }
    }

    private static void applyViewFrameRateIfSupported(View view, float rate) {
        if (Build.VERSION.SDK_INT < 36) return;
        if (!reflectionChecked) {
            reflectionChecked = true;
            try {
                setRequestedFrameRateMethod = View.class.getMethod("setRequestedFrameRate", float.class);
            } catch (Throwable ignored) {
                setRequestedFrameRateMethod = null;
            }
        }
        if (setRequestedFrameRateMethod != null) {
            try {
                setRequestedFrameRateMethod.invoke(view, rate);
            } catch (Throwable ignored) {
            }
        }
    }

    private final class SurfaceBinding implements SurfaceHolder.Callback {
        private final SurfaceView view;
        private float targetRate = 0f;
        float submittedRate = -1f;

        SurfaceBinding(SurfaceView view) {
            this.view = view;
            view.getHolder().addCallback(this);
        }

        boolean isValid() {
            Surface s = view.getHolder().getSurface();
            return s != null && s.isValid();
        }

        void applyRate(float rate, boolean forceRetry) {
            targetRate = rate;
            if (Build.VERSION.SDK_INT < 30) return;
            Surface surface = view.getHolder().getSurface();
            if (surface == null || !surface.isValid()) {
                submittedRate = -1f;
                return;
            }
            if (!forceRetry && Math.abs(submittedRate - rate) < 0.1f) {
                return;
            }
            try {
                if (Build.VERSION.SDK_INT >= 31) {
                    surface.setFrameRate(
                            rate,
                            Surface.FRAME_RATE_COMPATIBILITY_DEFAULT,
                            Surface.CHANGE_FRAME_RATE_ONLY_IF_SEAMLESS
                    );
                } else {
                    surface.setFrameRate(rate, Surface.FRAME_RATE_COMPATIBILITY_DEFAULT);
                }
                submittedRate = rate;
            } catch (Throwable e) {
                submittedRate = -1f;
                Log.w(TAG, "setFrameRate failed: " + e.getMessage());
            }
        }

        @Override
        public void surfaceCreated(SurfaceHolder holder) {
            submittedRate = -1f;
            applyRate(targetRate, true);
        }

        @Override
        public void surfaceChanged(SurfaceHolder holder, int format, int width, int height) {
            applyRate(targetRate, true);
        }

        @Override
        public void surfaceDestroyed(SurfaceHolder holder) {
            submittedRate = -1f;
        }

        void close() {
            view.getHolder().removeCallback(this);
            applyRate(0f, true);
        }
    }

    @Override
    public void onGlobalLayout() {
        if (active) {
            bindRenderingViews(requestedRate, false);
        }
    }

    @Override
    public void onDisplayAdded(int displayId) {
        refresh();
    }

    @Override
    public void onDisplayRemoved(int displayId) {
        refresh();
    }

    @Override
    public void onDisplayChanged(int displayId) {
        Display d = currentDisplay();
        if (d != null && d.getDisplayId() == displayId) {
            refresh();
        }
    }
}
