package com.example.smart_navigation

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var sharedDetectorHelper: MediaPipeObjectDetectorHelper? = null
    private var visionPlugin: OnDeviceVisionPlugin? = null
    private var arCoreDepthPlugin: ArCoreDepthPlugin? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val helper = MediaPipeObjectDetectorHelper(applicationContext)
        sharedDetectorHelper = helper

        visionPlugin = OnDeviceVisionPlugin(applicationContext, helper)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.technocrat.drishti/on_device_vision",
        ).setMethodCallHandler(visionPlugin)

        val arPlugin = ArCoreDepthPlugin(
            context = applicationContext,
            textureRegistry = flutterEngine.renderer,
            detectorHelper = helper,
        )
        arCoreDepthPlugin = arPlugin
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.technocrat.drishti/arcore_depth",
        ).setMethodCallHandler(arPlugin)
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "org.technocrat.drishti/arcore_depth_frames",
        ).setStreamHandler(arPlugin)
    }

    override fun onPause() {
        arCoreDepthPlugin?.onHostPause()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        arCoreDepthPlugin?.onHostResume()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        arCoreDepthPlugin?.dispose()
        arCoreDepthPlugin = null
        visionPlugin?.cleanup()
        visionPlugin = null
        sharedDetectorHelper?.destroy()
        sharedDetectorHelper = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
