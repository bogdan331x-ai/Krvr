import java.util.Properties

val releaseKeyPropertiesFile = rootProject.file("key.properties")
val releaseKeyProperties = Properties()
if (releaseKeyPropertiesFile.exists()) {
    releaseKeyPropertiesFile.inputStream().use(releaseKeyProperties::load)
}
val signingEnvironmentNames = listOf(
    "ANDROID_KEYSTORE_PATH",
    "ANDROID_KEYSTORE_PASSWORD",
    "ANDROID_KEY_ALIAS",
    "ANDROID_KEY_PASSWORD",
)
val useSigningEnvironment = signingEnvironmentNames.any { System.getenv(it) != null }
val releaseStoreFile = if (useSigningEnvironment) System.getenv("ANDROID_KEYSTORE_PATH")
    else releaseKeyProperties.getProperty("storeFile")
val releaseStorePassword = if (useSigningEnvironment) System.getenv("ANDROID_KEYSTORE_PASSWORD")
    else releaseKeyProperties.getProperty("storePassword")
val releaseKeyAlias = if (useSigningEnvironment) System.getenv("ANDROID_KEY_ALIAS")
    else releaseKeyProperties.getProperty("keyAlias")
val releaseKeyPassword = if (useSigningEnvironment) System.getenv("ANDROID_KEY_PASSWORD")
    else releaseKeyProperties.getProperty("keyPassword")
val releaseSigningRequested = useSigningEnvironment || releaseKeyPropertiesFile.exists()
val releaseSigningConfigured = listOf(
    releaseStoreFile,
    releaseStorePassword,
    releaseKeyAlias,
    releaseKeyPassword,
).all { !it.isNullOrBlank() }

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.example.flutter_application_ski"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_21
        targetCompatibility = JavaVersion.VERSION_21
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.flutter_application_ski"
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
        create("release") {
            if (releaseSigningConfigured) {
                keyAlias = releaseKeyAlias
                keyPassword = releaseKeyPassword
                storeFile = file(requireNotNull(releaseStoreFile))
                storePassword = releaseStorePassword
            } else {
                initWith(getByName("debug"))
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName("release")
        }
    }
}

tasks.configureEach {
    if (name == "preReleaseBuild") {
        doFirst {
            check(releaseSigningConfigured || (!releaseSigningRequested && System.getenv("CI") == null)) {
                "Incomplete Android release signing configuration, or missing credentials in CI. Set all ANDROID_KEYSTORE_* and ANDROID_KEY_* variables or configure android/key.properties locally."
            }
            if (releaseSigningConfigured) {
                check(file(requireNotNull(releaseStoreFile)).isFile) {
                    "The configured Android release keystore does not exist."
                }
            } else {
                logger.warn("Android release build is using the local debug signing key; it cannot update an app signed with a different key.")
            }
        }
    }
}

dependencies {
    implementation(platform("com.google.firebase:firebase-bom:35.2.0"))
    // Keep these SDKs API 23-compatible while retaining the requested BoM.
    implementation("com.google.firebase:firebase-auth") {
        version {
            strictly("24.1.0")
        }
    }
    implementation("com.google.firebase:firebase-firestore") {
        version {
            strictly("26.3.0")
        }
    }
    implementation("com.google.firebase:firebase-common") {
        version {
            strictly("22.0.1")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_21
    }
}

flutter {
    source = "../.."
}
