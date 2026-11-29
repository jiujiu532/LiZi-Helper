package com.lizi.helper;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

/**
 * 开机只重注册方案 B 闹钟（不立刻领奖）；
 * 到点 action {@link HelperPlugin#SCHEDULE_ACTION} 才起 RewardService，再排下一次。
 * 旧 09:05 action {@link HelperPlugin#LEGACY_ALARM_ACTION} 忽略。
 */
public class BootReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context ctx, Intent i) {
        String action = i == null ? null : i.getAction();
        Log.i(HelperPlugin.TAG, "BootReceiver action=" + action);
        if (Intent.ACTION_BOOT_COMPLETED.equals(action)
                || "android.intent.action.QUICKBOOT_POWERON".equals(action)) {
            HelperPlugin.onBoot(ctx);
            return;
        }
        if (HelperPlugin.SCHEDULE_ACTION.equals(action)) {
            HelperPlugin.onScheduleAlarm(ctx);
            return;
        }
        if (HelperPlugin.LEGACY_ALARM_ACTION.equals(action)) {
            Log.i(HelperPlugin.TAG, "ignore legacy 09:05 alarm");
            HelperPlugin.cancelLegacyAlarm(ctx);
        }
    }
}
