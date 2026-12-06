import java.io.FileInputStream
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "com.skyrush.sky_rush"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.skyrush.sky_rush"
        // google_mobile_ads requires Android API 23+
        minSdk = maxOf(flutter.minSdkVersion, 23)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        // Google official test App ID during development; switch via -PADMOB_PROD=true
        // or --dart-define=ADMOB_PRODUCTION=true for Play Store release builds.
        val dartDefinesRaw = project.findProperty("dart-defines")?.toString() ?: ""
        val decodedDartDefines = if (dartDefinesRaw.isNotEmpty()) {
            dartDefinesRaw.split(",").mapNotNull { entry ->
                try {
                    String(Base64.getDecoder().decode(entry), Charsets.UTF_8)
                } catch (_: Exception) {
                    null
                }
            }
        } else {
            emptyList()
        }
        val admobProdProp = project.findProperty("ADMOB_PROD")?.toString()
        val isBundleReleaseTask = gradle.startParameter.taskNames.any {
            it.contains("bundleRelease", ignoreCase = true)
        }
        val useProductionAdMob = when {
            admobProdProp != null -> admobProdProp.toBoolean()
            decodedDartDefines.contains("ADMOB_PRODUCTION=true") -> true
            else -> isBundleReleaseTask
        }
        val testAdmobAppId = "ca-app-pub-3940256099942544~3347511713"
        val productionAdmobAppId = "ca-app-pub-9007636609574082~6324362938"
        manifestPlaceholders["admobAppId"] =
            if (useProductionAdMob) productionAdmobAppId else testAdmobAppId
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                val alias = keystoreProperties.getProperty("keyAlias")?.trim()
                val keyPass = keystoreProperties.getProperty("keyPassword")
                val storePath = keystoreProperties.getProperty("storeFile")?.trim()
                val storePass = keystoreProperties.getProperty("storePassword")
                require(
                    !alias.isNullOrEmpty() && !keyPass.isNullOrEmpty() &&
                        !storePath.isNullOrEmpty() && !storePass.isNullOrEmpty()
                ) {
                    "android/key.properties must define keyAlias, keyPassword, storeFile, and storePassword."
                }
                val resolvedStore = file(storePath).let { candidate ->
                    if (candidate.isAbsolute) candidate else rootProject.file(storePath)
                }
                require(resolvedStore.exists()) {
                    "Upload keystore not found at: ${resolvedStore.path}"
                }
                keyAlias = alias
                keyPassword = keyPass
                storeFile = resolvedStore
                storePassword = storePass
            }
        }
    }

    buildTypes {
        release {
            // Release builds must strictly use upload signing, never debug signing.
            signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

gradle.taskGraph.whenReady {
    val isReleasePackaging = allTasks.any { task ->
        task.project.path == ":app" &&
            (task.name.contains("BundleRelease", ignoreCase = true) ||
                task.name.contains("PackageRelease", ignoreCase = true) ||
                task.name.contains("ValidateSigningRelease", ignoreCase = true))
    }
    if (isReleasePackaging) {
        val kp = rootProject.file("key.properties")
        require(kp.exists()) {
            "Release builds require android/key.properties with upload keystore configuration. Debug signing is disabled for release."
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    implementation("com.google.android.gms:play-services-games-v2:20.1.2")
}

flutter {
    source = "../.."
}
