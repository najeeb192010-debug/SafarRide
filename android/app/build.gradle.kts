import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    id("com.google.gms.google-services")
}

val keystoreFile = rootProject.file("app/release-keystore.jks")

// CI env vars take precedence; fall back to android/key.properties for local dev (never committed).
val envStorePassword: String? = System.getenv("STORE_PASSWORD")
val envKeyAlias: String? = System.getenv("KEY_ALIAS")
val envKeyPassword: String? = System.getenv("KEY_PASSWORD")

var releaseStorePassword = envStorePassword.orEmpty()
var releaseKeyAlias = envKeyAlias.orEmpty()
var releaseKeyPassword = envKeyPassword.orEmpty()

// rootProject is the `android/` directory in a Flutter project, so this
// resolves to `android/key.properties` (local dev only, never committed).
val keyPropsFile = rootProject.file("key.properties")
if (keyPropsFile.exists() && releaseStorePassword.isEmpty()) {
    val props = Properties()
    FileInputStream(keyPropsFile).use { stream ->
        props.load(stream)
    }
    releaseStorePassword = props.getProperty("storePassword", releaseStorePassword)
    releaseKeyAlias = props.getProperty("keyAlias", releaseKeyAlias)
    releaseKeyPassword = props.getProperty("keyPassword", releaseKeyPassword)
}

android {
    namespace = "com.example.safarride"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    lint {
        abortOnError = false
        checkReleaseBuilds = false
    }

    signingConfigs {
        create("release") {
            storeFile = keystoreFile
            storePassword = releaseStorePassword
            keyAlias = releaseKeyAlias
            keyPassword = releaseKeyPassword
        }
    }

    defaultConfig {
        applicationId = "com.example.safarride"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter {
    source = "../.."
}

// Fail CI explicitly if release keystore secrets are missing; never fall back to debug signing.
afterEvaluate {
    if (gradle.startParameter.taskNames.any { it.contains("Release") }) {
        val missing = mutableListOf<String>()
        if (releaseStorePassword.isEmpty()) missing.add("STORE_PASSWORD")
        if (releaseKeyAlias.isEmpty()) missing.add("KEY_ALIAS")
        if (releaseKeyPassword.isEmpty()) missing.add("KEY_PASSWORD")
        if (!keystoreFile.exists()) missing.add("release-keystore.jks (storeFile)")
        if (missing.isNotEmpty()) {
            throw GradleException(
                "Release signing secrets are missing: ${missing.joinToString()}. " +
                "Configure KEYSTORE_BASE64, STORE_PASSWORD, KEY_ALIAS, KEY_PASSWORD in CI secrets. " +
                "CI will not silently fall back to debug signing."
            )
        }
    }
}
