package com.example.key_manager

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.embedding.engine.dart.DartExecutor

class MainActivity : FlutterActivity() {
    companion object {
        const val SHARED_ENGINE_ID = "keyboard_engine"
        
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
        // Don't call super - we're managing the engine ourselves
        // super.configureFlutterEngine(flutterEngine) would register default channels again
    }
}
