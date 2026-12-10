package com.lizi.helper;

import android.app.AlarmManager;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.util.Log;

/**
 * 开机、覆盖安装、系统改时/改时区、精确闹钟权限变更时只重注册方案 B 闹钟（不立刻领奖）；
 * 到点 action {@link HelperPlugin#SCHEDULE_ACTION} 才起 RewardService，再排下一次。
 * 旧 09:05 action {@link HelperPlugin#LEGACY_ALARM_ACTION} 忽略。
 */
public class BootReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context ctx, Intent i) {
        String action = i == null ? null : i.getAction();
        Log.i(HelperPlugin.TAG, "BootReceiver action=" + action);
        if (Intent.ACTION_BOOT_COMPLETED.equals(action)
                || "android.intent.action.QUICKBOOT_POWERON".equals(action)
                || Intent.ACTION_MY_PACKAGE_REPLACED.equals(action)
                || Intent.ACTION_TIME_CHANGED.equals(action)
                || Intent.ACTION_TIMEZONE_CHANGED.equals(action)
                || AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED.equals(action)) {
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
