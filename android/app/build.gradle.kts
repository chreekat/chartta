plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "net.chreekat.chartta.core"
    // Must match platformVersion and buildToolsVersion in ../../flake.nix.
    compileSdk { version = release(37) { minorApiLevel = 2 } }
    buildToolsVersion = "37.0.0"

    defaultConfig {
        // Beside the Flutter app on the phone, not in its place.
        applicationId = "net.chreekat.chartta.core"
        minSdk = 30
        targetSdk = 37
        versionCode = 1
        versionName = "0"
        ndk { abiFilters += "arm64-v8a" }
    }

    buildFeatures { compose = true }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // GHC's libraries are not stripped by Gradle: no NDK is installed for it.
    packaging { jniLibs { keepDebugSymbols += "**/*.so" } }
}

dependencies {
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.activity:activity-compose:1.13.0")
    implementation("org.maplibre.gl:android-sdk:13.8.0")
}
