# Flutter core & plugins
-keep class io.flutter.app.** { *; }
-keep class io.flutter.plugin.** { *; }
-keep class io.flutter.util.** { *; }
-keep class io.flutter.view.** { *; }
-keep class io.flutter.** { *; }
-keep class io.flutter.plugins.** { *; }

# LiZi native bridge, alarm receiver, FGS, and high refresh controller
-keep class com.lizi.helper.** { *; }

# Third-party plugins (file_picker / path_provider)
-keep class com.mr.flutter.plugin.filepicker.** { *; }

-dontwarn io.flutter.embedding.**
-dontwarn javax.annotation.**
