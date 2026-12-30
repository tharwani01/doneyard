import com.android.build.api.artifact.SingleArtifact
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The release key is never in the repo. Without it, the build still works but
// is signed with a debug key, and cannot update an installed release.
val releaseKey = Properties().apply {
    val file = rootProject.file("key.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

android {
    namespace = "app.doneyard"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "app.doneyard"
        // Android 9, the oldest version Health Connect supports.
        minSdk = 28
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (releaseKey.isNotEmpty()) {
            create("release") {
                storeFile = file(releaseKey.getProperty("storeFile"))
                storePassword = releaseKey.getProperty("storePassword")
                keyAlias = releaseKey.getProperty("keyAlias")
                keyPassword = releaseKey.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

/**
 * Every permission the app may ask for. Doneyard promises not to use the
 * internet, so a package that brings in another permission stops the build.
 */
val allowedPermissions = setOf(
    // Added by androidx.core and usable only by the app itself.
    "app.doneyard.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION",
)

abstract class CheckPermissions : DefaultTask() {
    @get:InputFile
    abstract val manifest: RegularFileProperty

    @get:Input
    abstract val allowed: SetProperty<String>

    @TaskAction
    fun check() {
        val asked = Regex("<uses-permission[^>]*android:name=\"([^\"]+)\"")
            .findAll(manifest.get().asFile.readText())
            .map { it.groupValues[1] }
            .toSet()
        val extra = asked - allowed.get()
        if (extra.isNotEmpty()) {
            throw GradleException(
                "The app asks for permissions that are not allowed: " +
                    extra.joinToString() +
                    ". See allowedPermissions in android/app/build.gradle.kts."
            )
        }
    }
}

androidComponents {
    // Debug builds need the internet permission for Flutter's own tools.
    onVariants(selector().withBuildType("release")) { variant ->
        val check = tasks.register<CheckPermissions>("checkReleasePermissions") {
            manifest.set(variant.artifacts.get(SingleArtifact.MERGED_MANIFEST))
            allowed.set(allowedPermissions)
        }
        tasks.matching { it.name == "assembleRelease" || it.name == "bundleRelease" }
            .configureEach { dependsOn(check) }
    }
}
