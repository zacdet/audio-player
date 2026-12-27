import org.jetbrains.kotlin.gradle.dsl.JvmTarget

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.compose)
}

android {
    namespace = "io.github.zacdet.audioplayer"
    compileSdk { version = release(37) { minorApiLevel = 2 } }

    defaultConfig {
        applicationId = "io.github.zacdet.audioplayer"
        minSdk = 29
        targetSdk = 36
        // Der Release-Workflow setzt beides aus dem Tag; ohne ihn ist es ein Entwicklungsstand.
        versionCode = providers.gradleProperty("versionCode").map { it.toInt() }.getOrElse(1)
        versionName = providers.gradleProperty("versionName").getOrElse("entwicklung")
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    // Schlüssel und Passwort kommen nur aus der Umgebung, nie aus dem Repo.
    val schluesseldatei = providers.environmentVariable("LAUSCHER_KEYSTORE").orNull
    signingConfigs {
        if (schluesseldatei != null) {
            create("release") {
                storeFile = file(schluesseldatei)
                storeType = "pkcs12"
                storePassword = providers.environmentVariable("LAUSCHER_KEYSTORE_PASSWORT").get()
                keyAlias = "lauscher"
                keyPassword = providers.environmentVariable("LAUSCHER_KEYSTORE_PASSWORT").get()
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            signingConfig = signingConfigs.findByName("release")
        }
    }

    buildFeatures { compose = true }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    // Die App ist nur deutsch.
    androidResources { localeFilters += "de" }
    packaging { resources.excludes += setOf("META-INF/{AL2.0,LGPL2.1}", "DebugProbesKt.bin") }
    lint {
        warningsAsErrors = false
        // Texte stehen wie in der iPhone-App im Code; „neuere Version da“ ist kein Fehler.
        disable += setOf("HardcodedText", "GradleDependency", "AndroidGradlePluginVersion", "OldTargetApi")
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(JvmTarget.JVM_17)
        optIn.addAll(
            "androidx.compose.foundation.ExperimentalFoundationApi",
            "androidx.compose.material3.ExperimentalMaterial3Api",
        )
    }
}

dependencies {
    implementation(project(":kern"))
    implementation(platform(libs.compose.bom))
    implementation(libs.compose.ui)
    implementation(libs.compose.foundation)
    implementation(libs.compose.material3)
    implementation(libs.compose.symbole)
    implementation(libs.activity.compose)
    implementation(libs.coroutines.android)
    implementation(libs.media3.exoplayer)
    implementation(libs.media3.session)

    androidTestImplementation(platform(libs.compose.bom))
    androidTestImplementation(libs.compose.test)
    androidTestImplementation(libs.test.junit)
    androidTestImplementation(libs.test.runner)
    androidTestImplementation(libs.test.uiautomator)
    debugImplementation(libs.compose.testmanifest)
}
