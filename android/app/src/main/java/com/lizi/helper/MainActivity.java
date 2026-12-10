package com.lizi.helper;

import android.content.ComponentCallbacks2;
import android.os.Bundle;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;

/**
 * Flutter 宿主 Activity。
 * 集成原生 120Hz 高刷新率控制器（适配 HyperOS / MIUI / ColorOS），
 * 并将 LoginClient / RewardService / BootReceiver 经 HelperPlugin 暴露给 Dart。
 */
public class MainActivity extends FlutterActivity {

    private HighRefreshRateController refreshController;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        refreshController = new HighRefreshRateController(this);
    }

    @Override
    public void configureFlutterEngine(FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        HelperPlugin.register(flutterEngine.getDartExecutor().getBinaryMessenger(), this);
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (refreshController != null) {
            refreshController.start();
        }
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        if (hasFocus && refreshController != null) {
            refreshController.refresh();
        }
    }

    @Override
    protected void onPause() {
        if (refreshController != null) {
            refreshController.stop();
        }
        super.onPause();
    }

    @Override
    public void onTrimMemory(int level) {
        super.onTrimMemory(level);
        // 退至后台（UI 不可见）或系统低内存时，主动触发引擎回收 GPU 纹理与字形缓存，大幅降低后台驻留 PSS
        if (level >= ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN) {
            FlutterEngine engine = getFlutterEngine();
            if (engine != null) {
                engine.getSystemChannel().sendMemoryPressureWarning();
            }
        }
    }

    @Override
    protected void onDestroy() {
        if (refreshController != null) {
            refreshController.stop();
        }
        super.onDestroy();
    }
}
