import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// An opt-in preview installs alongside normal builds and never uses the distribution key.
val previewBuild = providers.gradleProperty("LOCAL_PREVIEW").orNull == "true"
val signingPropertiesFile = rootProject.file("key.properties")
val signingProperties = if (!previewBuild && signingPropertiesFile.exists()) {
    require(signingPropertiesFile.isFile) { "android/key.properties must be a file" }
    Properties().apply {
        signingPropertiesFile.bufferedReader(Charsets.UTF_8).use { load(it) }
    }
} else {
    null
}

fun Properties.requiredValue(name: String): String =
    getProperty(name)?.takeIf { it.isNotBlank() }
        ?: throw GradleException("Missing $name in android/key.properties")

android {
    namespace = "com.example.nextclass"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        applicationId = "com.example.nextclass"
        if (previewBuild) {
            applicationIdSuffix = ".preview"
        }
        resValue("string", "app_name", if (previewBuild) "NextClass · 试用" else "NextClass")
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingProperties?.let { props ->
        signingConfigs.create("release") {
            storeFile = rootProject.file(props.requiredValue("storeFile")).also {
                require(it.isFile) { "The storeFile in android/key.properties does not exist" }
            }
            storePassword = props.requiredValue("storePassword")
            keyAlias = props.requiredValue("keyAlias")
            keyPassword = props.requiredValue("keyPassword")
        }
    }
    if (signingProperties == null && gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }) {
        logger.warn("This build uses a debug signing key and is for testing only.")
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (signingProperties == null) "debug" else "release")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5")
}

flutter {
    source = "../.."
}
