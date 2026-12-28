# R8 rules of the release build, on top of Flutter's own and of those that the libraries bring.

# flutter_local_notifications stores scheduled notifications as JSON (gson, by field name) and reads them
# back after a reboot or an update. The names must be the same in every release, so they aren't shortened.
-keep class com.dexterous.flutterlocalnotifications.models.** { *; }

# The export page of the legacy importer calls these by name from JavaScript.
-keepclassmembers class * {
    @android.webkit.JavascriptInterface <methods>;
}

# Readable stack traces in crash reports
-keepattributes SourceFile,LineNumberTable
