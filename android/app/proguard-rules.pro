# Flutter engine & wrapper rules
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# Keep MainActivity & platform channel methods invoked reflectively/by name
-keep class com.grs.postpurush.** { *; }

# Avoid R8 missing-class noise from Play Core split compat references in Flutter engine
-dontwarn com.google.android.play.core.**
