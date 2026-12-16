package com.alumunion.alumunion_app

import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.alumunion.app/home_widget")
            .setMethodCallHandler { call, result ->
                if (call.method == "show") {
                    MemberWidget.show(applicationContext, call.arguments as String?)
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }
}
