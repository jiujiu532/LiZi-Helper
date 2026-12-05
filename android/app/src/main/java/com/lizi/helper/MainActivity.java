package com.lizi.helper;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;

/**
 * Flutter 宿主 Activity。旧版手写 LinearLayout UI 已由 Flutter 取代；
 * 旧 Java 类（LoginClient / RewardService / BootReceiver）经 HelperPlugin 暴露给 Dart。
 */
public class MainActivity extends FlutterActivity {

    @Override
    public void configureFlutterEngine(io.flutter.embedding.engine.FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        HelperPlugin.register(flutterEngine.getDartExecutor().getBinaryMessenger(), this);
    }
}
