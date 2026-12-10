package com.example.phone

import android.content.Intent
import android.content.IntentFilter
import android.os.BatteryManager
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // App chạy toàn màn hình che mất thanh trạng thái: Flutter hỏi % pin ở đây để tự hiện lên.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "deckapp/battery")
            .setMethodCallHandler { call, result ->
                if (call.method != "get") return@setMethodCallHandler result.notImplemented()
                // Tin pin "dính" của Android: đọc ngay, không cần đăng ký nghe hay xin quyền.
                val i = registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
                val level = i?.getIntExtra(BatteryManager.EXTRA_LEVEL, -1) ?: -1
                val scale = i?.getIntExtra(BatteryManager.EXTRA_SCALE, -1) ?: -1
                val plugged = (i?.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) ?: 0) != 0
                if (level < 0 || scale <= 0) result.success(null)
                else result.success(mapOf("level" to level * 100 / scale, "charging" to plugged))
            }
        // Tên điện thoại hiện trong hộp "Cho phép kết nối?" trên máy tính. Tên người dùng đặt (Samsung: "Galaxy A30"),
        // không có thì tên kiểu máy (SM-A305F). Không cần quyền.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "deckapp/device")
            .setMethodCallHandler { call, result ->
                if (call.method != "name") return@setMethodCallHandler result.notImplemented()
                val named = android.provider.Settings.Global.getString(contentResolver, "device_name")
                result.success(if (named.isNullOrBlank()) android.os.Build.MODEL else named)
            }
        // "Luôn sáng" chọn trong Studio: cờ của cửa sổ app, tự hết tác dụng khi rời app, không cần quyền.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "deckapp/screen")
            .setMethodCallHandler { call, result ->
                if (call.method != "keepOn") return@setMethodCallHandler result.notImplemented()
                if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                result.success(null)
            }
    }
}
