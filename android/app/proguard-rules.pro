# R8 / ProGuard keep rules for Drishti Smart Navigation (Android)

# App entry point & native MethodChannel/EventChannel plugins
-keep class com.example.smart_navigation.** { *; }

# MediaPipe Tasks Vision (0.10.35) JNI, Protobuf, and logging
-keep class com.google.mediapipe.** { *; }
-keep class * implements com.google.mediapipe.** { *; }
-keepclassmembers class com.google.mediapipe.**$$ExternalSyntheticLambda* { *; }
-keep class com.google.mediapipe.proto.** { *; }
-keep class com.google.protobuf.** { *; }
-keepclassmembers class * extends com.google.protobuf.GeneratedMessageLite { *; }
-keepclassmembers class com.google.protobuf.** { *; }
-keep class com.google.common.flogger.** { *; }
-keepclassmembers class com.google.common.flogger.** { *; }

# ARCore (1.57.0) JNI bindings and Session/Depth APIs
-keep class com.google.ar.core.** { *; }
-keepclassmembers class com.google.ar.core.** {
    native <methods>;
    <fields>;
    <init>;
}
-keepclassmembers enum com.google.ar.core.** { *; }
-keepattributes Signature,*Annotation*,EnclosingMethod,InnerClasses
