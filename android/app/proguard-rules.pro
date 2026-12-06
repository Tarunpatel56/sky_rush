# Keep Flutter wrapper, plugins, and native JNI audio/preferences/billing/admob hooks intact under R8
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.plugins.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.embedding.** { *; }
-keepclassmembers class * {
    @io.flutter.embedding.engine.plugins.FlutterPlugin <init>(...);
}
-keep class xyz.luan.audioplayers.** { *; }
-keep class com.android.billingclient.** { *; }
-keep class com.google.android.gms.ads.** { *; }
-keep class com.google.android.gms.games.** { *; }
-keep class com.google.android.gms.common.api.** { *; }
-keep class com.abedalkareem.games_services.** { *; }

# Keep Room generated database implementations & constructors (required by WorkManager / AdMob under R8 full mode)
-keep class * extends androidx.room.RoomDatabase {
    <init>();
    *;
}
-keep class androidx.room.** { *; }
-keep class androidx.work.** { *; }
-keep class androidx.startup.** { *; }
-keep class androidx.sqlite.** { *; }

# Suppress optional deferred-component Play Core references in Flutter embedding
-dontwarn com.google.android.play.core.splitcompat.SplitCompatApplication
-dontwarn com.google.android.play.core.splitinstall.SplitInstallException
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManager
-dontwarn com.google.android.play.core.splitinstall.SplitInstallManagerFactory
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest$Builder
-dontwarn com.google.android.play.core.splitinstall.SplitInstallRequest
-dontwarn com.google.android.play.core.splitinstall.SplitInstallSessionState
-dontwarn com.google.android.play.core.splitinstall.SplitInstallStateUpdatedListener
-dontwarn com.google.android.play.core.tasks.OnFailureListener
-dontwarn com.google.android.play.core.tasks.OnSuccessListener
-dontwarn com.google.android.play.core.tasks.Task
