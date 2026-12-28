package cn.gridnova.campus

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.app.AlarmManager
import android.util.Log

/**
 * 系统重启 / 时间变更后恢复提醒。
 *
 * ## 为什么需要它
 *
 * AlarmManager 排的任务**全部存在内存里**，设备重启会清空。
 * 应用重新打开时会重排，但用户重启手机后未必马上开应用——
 * 那段时间的提醒就丢了。
 *
 * 这个 Receiver 不依赖 Flutter 引擎：开机时 Dart 侧还没起来，
 * 直接从 SharedPreferences 读回上次的 payload 重新 setExact。
 *
 * ## 处理的事件
 *
 * - `BOOT_COMPLETED`：正常开机
 * - `LOCKED_BOOT_COMPLETED`：直接启动（设备加密，用户还没解锁）
 * - `MY_PACKAGE_REPLACED`：应用更新后（更新会清掉 alarm）
 * - `TIME_SET` / `TIMEZONE_CHANGED`：时区或系统时间被改
 *
 * 时间变更也要重排，因为 setExact 用的是绝对时间戳，
 * 时区变了之后「课前 20 分钟」对应的绝对时间也变了。
 */
class BootReceiver : BroadcastReceiver() {

    companion object {
        private const val TAG = "BootReceiver"

        /**
         * 调试用 action。
         *
         * 系统的 BOOT_COMPLETED / TIME_SET 都是受保护广播，
         * adb shell 没有权限发送，没法在真机上验证恢复逻辑。
         * 这个自定义 action 走同一段代码，可以手动触发：
         *
         *   adb shell am broadcast -a cn.gridnova.campus.DEBUG_RESTORE \
         *     -n cn.gridnova.campus.debug/cn.gridnova.campus.BootReceiver
         *
         * 只在 debug 包里注册（见 debug/AndroidManifest.xml），
         * release 包不会暴露这个入口。
         */
        const val DEBUG_ACTION = "cn.gridnova.campus.DEBUG_RESTORE"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return

        when (action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_LOCKED_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED,
            DEBUG_ACTION -> {
                // 只在这些事件上重排，其他广播直接忽略
            }
            else -> return
        }

        try {
            // 通知渠道也要重建：重启后渠道定义不会丢，但应用更新后
            // 改了渠道参数需要重新 apply
            NotifyChannels.ensure(context)

            val n = ReminderScheduler.restore(context)
            val liveUpdates = LiveUpdateScheduler.restore(context)
            Log.i(TAG, "收到 $action，恢复 $n 条提醒和 $liveUpdates 个课程实时活动")
        } catch (e: Exception) {
            // 开机接收器里抛异常会被系统记一笔，但不会崩应用。
            // 还是吞掉更稳——提醒恢复失败不该影响开机。
            Log.w(TAG, "恢复提醒失败", e)
        }
    }
}
