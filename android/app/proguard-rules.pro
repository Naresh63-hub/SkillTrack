# Preserve Gson generic signatures, annotations, and flutter_local_notifications models
-keepattributes Signature
-keepattributes *Annotation*

-keep class com.dexterous.flutterlocalnotifications.** { *; }
-keepclassmembers class com.dexterous.flutterlocalnotifications.** { *; }

-keep class com.google.gson.** { *; }
-keep class * implements com.google.gson.TypeAdapterFactory
-keep class * implements com.google.gson.JsonSerializer
-keep class * implements com.google.gson.JsonDeserializer

-keep class com.skilltrack.app.** { *; }
