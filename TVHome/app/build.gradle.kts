import java.net.HttpURLConnection
import java.net.URI

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.tvhome.launcher"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.tvhome.launcher"
        minSdk = 22          // Fire OS 5 and newer
        targetSdk = 34
        versionCode = 68
        versionName = "KryptonV12"
    }

    buildFeatures { buildConfig = true }

    // two apps from one code base: the Fire TV launcher, and a touch version for tablets
    flavorDimensions += "device"
    productFlavors {
        create("tv") {
            dimension = "device"
        }
        create("tablet") {
            dimension = "device"
            applicationId = "com.tvhome.tablet"
        }
        // the Fire TV app to give to other people: no secret account code in Settings
        create("share") {
            dimension = "device"
        }
    }

    // one fixed key, so APKs built on GitHub install over each other
    signingConfigs {
        create("tvhome") {
            storeFile = file("tvhome.keystore")
            storePassword = "tvhome123"
            keyAlias = "tvhome"
            keyPassword = "tvhome123"
        }
    }
    buildTypes {
        debug {
            signingConfig = signingConfigs.getByName("tvhome")
        }
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.getByName("tvhome")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions { jvmTarget = "17" }
}

dependencies {
    // ExoPlayer (Media3) plays IPTV (MPEG-TS / HLS) and Jellyfin (direct play + HLS transcodes)
    val media3 = "1.4.1"
    implementation("androidx.media3:media3-exoplayer:$media3")
    implementation("androidx.media3:media3-exoplayer-hls:$media3")
    implementation("androidx.media3:media3-ui:$media3")
    implementation("androidx.annotation:annotation-experimental:1.4.1")
}

/* ---------------------------------------------------------------------------
   One click in Android Studio: Gradle panel → TVHome → app → Tasks → tvhome → installFromGitHub
   (or in the Terminal tab:  ./gradlew installFromGitHub)
   Downloads the latest TVHome.apk that GitHub built, connects to the Fire Stick and installs it.
   Fire Stick address can be changed with:  ./gradlew installFromGitHub -PfireStick=192.168.1.50
   --------------------------------------------------------------------------- */
tasks.register("installFromGitHub") {
    group = "tvhome"
    description = "Download the latest TVHome.apk from GitHub and install it on the Fire Stick"
    val sdkDir = android.sdkDirectory
    val apk = layout.buildDirectory.file("github/TVHome.apk")
    val stick = (project.findProperty("fireStick") as String?) ?: "192.168.1.114"
    doLast {
        val adb = File(sdkDir, "platform-tools/" + if (System.getProperty("os.name").lowercase().contains("win")) "adb.exe" else "adb")
        check(adb.exists()) { "adb not found at $adb — install Android SDK Platform-Tools in Android Studio's SDK Manager" }
        fun run(vararg args: String): String {
            val p = ProcessBuilder(adb.absolutePath, *args).redirectErrorStream(true).start()
            val out = p.inputStream.bufferedReader().readText().trim()
            p.waitFor()
            println("adb ${args.joinToString(" ")}\n$out")
            return out
        }

        // 1. download (GitHub redirects to its file server)
        val out = apk.get().asFile
        out.parentFile.mkdirs()
        var url = "https://github.com/Ollyisgreat/iptv-home/releases/latest/download/TVHome.apk"
        var conn: HttpURLConnection
        var hops = 0
        while (true) {
            conn = URI(url).toURL().openConnection() as HttpURLConnection
            conn.instanceFollowRedirects = false
            conn.setRequestProperty("User-Agent", "TVHome-installer")
            val code = conn.responseCode
            if (code in 300..399 && hops++ < 10) { url = conn.getHeaderField("Location"); conn.disconnect(); continue }
            check(code == 200) { "Download failed: HTTP $code from $url" }
            break
        }
        conn.inputStream.use { input -> out.outputStream().use { input.copyTo(it) } }
        println("Downloaded ${out.length() / 1024} KB to $out")

        // 2. connect to the Fire Stick
        run("connect", "$stick:5555")

        // 3. install (an old copy signed on this Mac has to be removed once first)
        var res = run("-s", "$stick:5555", "install", "-r", out.absolutePath)
        if (res.contains("INSTALL_FAILED_UPDATE_INCOMPATIBLE") || res.contains("signatures do not match")) {
            println("Old TV Home was signed with a different key: removing it once (its saved settings are cleared).")
            run("-s", "$stick:5555", "uninstall", "com.tvhome.launcher")
            res = run("-s", "$stick:5555", "install", out.absolutePath)
        }
        check(res.contains("Success")) { "Install didn't succeed — see the adb output above" }

        // 4. open it
        run("-s", "$stick:5555", "shell", "monkey", "-p", "com.tvhome.launcher", "-c", "android.intent.category.LAUNCHER", "1")
        println("TV Home installed and opened on $stick")
    }
}
