plugins {
    id("com.android.application") version "8.13.2"
    id("org.jetbrains.kotlin.android") version "2.2.21"
}
android {
    namespace = "com.eern10.skilltype.android"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.eern10.skilltype.android"
        minSdk = 31
        targetSdk = 36
        versionCode = 7
        versionName = "0.7"
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
}
kotlin { jvmToolchain(17) }
