package com.example.key_manager

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        const val SHARED_ENGINE_ID = "keyboard_engine"
        private const val LAUNCH_PREFS = "launch_actions"
        private const val KEY_PENDING_ACTION = "pending_action"
        private const val KEY_AUTO_PICK_FILE = "auto_pick_file"
        private const val KEY_AUTO_ENCRYPT = "auto_encrypt"
        private const val KEY_OPEN_ENCRYPT_FILE = "open_encrypt_file"

        fun setPendingOpenEncryptFile(context: Context, autoPickFile: Boolean, autoEncrypt: Boolean = false) {
            context.getSharedPreferences(LAUNCH_PREFS, Context.MODE_PRIVATE)
                .edit()
                .putString(KEY_PENDING_ACTION, KEY_OPEN_ENCRYPT_FILE)
                .putBoolean(KEY_AUTO_PICK_FILE, autoPickFile)
                .putBoolean(KEY_AUTO_ENCRYPT, autoEncrypt)
                .apply()
        }

        private fun getAndClearPendingAction(context: Context): Map<String, Any>? {
            val prefs = context.getSharedPreferences(LAUNCH_PREFS, Context.MODE_PRIVATE)
            val action = prefs.getString(KEY_PENDING_ACTION, null) ?: return null
            val autoPick = prefs.getBoolean(KEY_AUTO_PICK_FILE, false)
            val autoEncrypt = prefs.getBoolean(KEY_AUTO_ENCRYPT, false)

            prefs.edit()
                .remove(KEY_PENDING_ACTION)
                .remove(KEY_AUTO_PICK_FILE)
                .remove(KEY_AUTO_ENCRYPT)
                .apply()

            return mapOf(
                "action" to action,
                "autoPickFile" to autoPick,
                "autoEncrypt" to autoEncrypt,
            )
        }
        
        // Create a standalone engine for background use
        fun getOrCreateSharedEngine(context: Context): FlutterEngine {
            // Check if we already have a cached engine
            var engine = FlutterEngineCache.getInstance().get(SHARED_ENGINE_ID)
            
            if (engine == null) {
                // Create a new standalone engine
                engine = FlutterEngine(context.applicationContext)
                
                // Start executing Dart code
                engine.dartExecutor.executeDartEntrypoint(
                    DartExecutor.DartEntrypoint.createDefault()
                )
                
                // Cache it for reuse
                FlutterEngineCache
                    .getInstance()
                    .put(SHARED_ENGINE_ID, engine)
            }
            
            return engine
        }
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine {
        // Use the shared engine instead of creating a new one
        return getOrCreateSharedEngine(context)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.example.key_manager/launch")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAndClearPendingAction" -> {
                        result.success(getAndClearPendingAction(this))
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
