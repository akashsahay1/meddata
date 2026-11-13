# Flutter / plugin ProGuard rules for release shrinking.

# Keep Flutter embedding.
-keep class io.flutter.** { *; }
-dontwarn io.flutter.**

# flutter_local_notifications (uses Gson serialization for scheduled notifications).
-keep class com.dexterous.** { *; }
-keep class com.google.gson.** { *; }
-keepattributes Signature
-keepattributes *Annotation*

# Google Play Billing ships its own consumer rules; keep signatures for
# the plugin's generated message classes.
-keepattributes *Annotation*,Signature,InnerClasses,EnclosingMethod

# WorkManager (background expiry checks).
-keep class androidx.work.** { *; }
