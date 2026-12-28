import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The app's own key, which every version has to be signed with: its .properties file, outside git, by its path
// in ANDROID_KEY (scripts/android-key.sh makes both). Without it a release build stops, or takes this computer's
// debug key where ANDROID_DEBUG_KEY=1 asks for it: such an app is only for trying, no version updates it.
val keyFile = System.getenv("ANDROID_KEY")?.takeIf { it.isNotEmpty() }?.let { File(it) }
val key = keyFile?.let { file ->
    if (!file.isFile) throw GradleException("ANDROID_KEY: there is no file at $file")
    Properties().apply { file.inputStream().use { load(it) } }
}
fun keyValue(name: String): String =
    key?.getProperty(name)?.takeIf { it.isNotEmpty() } ?: throw GradleException("ANDROID_KEY: $keyFile has no $name")

android {
    namespace = "com.angelogerminario.noteduo"
    // Flutter's own is 36; flutter_local_notifications needs 37.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // java.time on older Androids (flutter_local_notifications).
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // The iOS and Mac apps' bundle id.
        applicationId = "com.angelogerminario.noteduo"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (key != null) {
            create("release") {
                // Beside the .properties file, or a whole path.
                storeFile = keyFile!!.absoluteFile.parentFile.resolve(keyValue("storeFile"))
                storePassword = keyValue("storePassword")
                keyAlias = keyValue("keyAlias")
                keyPassword = keyValue("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = when {
                key != null -> signingConfigs.getByName("release")
                System.getenv("ANDROID_DEBUG_KEY") == "1" -> signingConfigs.getByName("debug")
                else -> null
            }
        }
    }
}

// Only for phones with a 64-bit ARM processor, what is built and tried. A library that comes for others too would
// let the app be installed there, without the rest of it.
androidComponents {
    onVariants(selector().withBuildType("release")) { variant ->
        variant.packaging.jniLibs.excludes.addAll("lib/armeabi-v7a/**", "lib/x86/**", "lib/x86_64/**")
    }
}

// Not an unsigned app, which only fails once it is on a phone. Said before anything is built.
gradle.taskGraph.whenReady {
    val release = allTasks.any { it.project == project && (it.name == "assembleRelease" || it.name == "bundleRelease") }
    if (release && key == null && System.getenv("ANDROID_DEBUG_KEY") != "1") {
        throw GradleException(
            "No signing key: set ANDROID_KEY (scripts/android-key.sh), or ANDROID_DEBUG_KEY=1 to only try the app.",
        )
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
