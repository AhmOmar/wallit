import java.util.Properties
import java.io.FileInputStream
import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// مفتاح توقيع نسخة النشر على Google Play (انظر الدليل: docs/دليل_الإعداد_والنشر.md)
val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

// نسخة Google Play بتتبني بمفتاح RevenueCat (RC_ANDROID_KEY). جوجل بيمنع صلاحية قراءة الرسايل
// للتطبيقات اللي مش تطبيق الرسايل الافتراضي، فبنشيلها من النسخة دي بس. نسخ البيع المباشر والشخصية بتقرا رسايل البنوك.
val dartDefines: List<String> = (project.findProperty("dart-defines") as String?).orEmpty()
    .split(",").filter { it.isNotBlank() }
    .map { String(Base64.getDecoder().decode(it)) }
val isPlayStoreBuild = dartDefines.any { it.startsWith("RC_ANDROID_KEY=") && it.length > "RC_ANDROID_KEY=".length }

android {
    namespace = "com.wallit.wallit"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.wallit.wallit"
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
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties["keyAlias"] as String
                keyPassword = keystoreProperties["keyPassword"] as String
                storeFile = file(keystoreProperties["storeFile"] as String)
                storePassword = keystoreProperties["storePassword"] as String
            }
        }
    }

    if (isPlayStoreBuild) {
        sourceSets.getByName("release").manifest.srcFile("src/playstore/AndroidManifest.xml")
    }

    buildTypes {
        release {
            // تصغير وتشويش كود أندرويد (R8) يصعّب الهندسة العكسية والتعديل على التطبيق.
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            // إذا لم يوجد key.properties تُوقَّع بمفتاح التجربة حتى يعمل flutter run --release
            signingConfig = if (keystorePropertiesFile.exists())
                signingConfigs.getByName("release") else signingConfigs.getByName("debug")
        }
        // النسخة الشخصية (profile) بنفس المفتاح الثابت: ربط Google Drive بيتعرف على التطبيق
        // من بصمة المفتاح (SHA-1)، ومفتاح التجربة بيتغير مع كل بناء على GitHub.
        configureEach {
            if (name == "profile" && keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            }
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

dependencies {
    // ثيم AppCompat مطلوب لنافذة البصمة على أندرويد 8 وأقدم
    implementation("androidx.appcompat:appcompat:1.7.0")
    // النسخ الاحتياطي التلقائي: جدولة في الخلفية والرفع على Google Drive
    implementation("androidx.work:work-runtime:2.10.1")
    implementation("com.google.android.gms:play-services-auth:21.3.0")
}
