# Flutter and the Google/Firebase Android SDKs provide consumer R8 rules.
# Keep the Android activity entry point invoked by the manifest.
-keep class com.altverse.app.MainActivity { *; }

# Keep Android Credential Manager & Google Identity classes used via reflection/Pigeon in R8 release builds.
-keep class androidx.credentials.** { *; }
-keep class com.google.android.libraries.identity.googleid.** { *; }
-keep class io.flutter.plugins.googlesignin.** { *; }
