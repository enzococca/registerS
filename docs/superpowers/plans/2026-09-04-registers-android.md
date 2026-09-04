# RegisterS Android Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the Android RegisterS app (system-wide screen recording via MediaProjection in a foreground service, optional mic mixed with internal audio, floating front-camera overlay, multi-range trim editor, compressed export) as a signed release APK.

**Architecture:** One activity with Compose screens (Home, Editor). Recording runs in a foreground service that owns MediaProjection, VirtualDisplay, MediaCodec/MediaMuxer and the audio mixer; the camera overlay is a WindowManager overlay owned by the same service. Editing uses the pure `EditModel`; export uses Media3 Transformer with one clipped item per kept segment.

**Tech Stack:** Kotlin 2.2, Jetpack Compose (BOM 2025.06.01), Media3 1.7.1 (ExoPlayer + Transformer), CameraX 1.4.2, AGP 8.11.1, Gradle 8.14 wrapper, JUnit 4.

**Spec:** `docs/superpowers/specs/2026-09-04-registers-design.md`

## Global Constraints

- `applicationId com.enzo.registers`, `minSdk 29`, `targetSdk 35`, `compileSdk 35`.
- Package `com.enzo.registers`. Italian strings in `values/strings.xml`, English in `values-en/strings.xml`.
- No AI attribution in commits. Keystore and `keystore.properties` are git-ignored.
- JDK for Gradle: `export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"`; SDK: `android/local.properties` with `sdk.dir=/Users/enzo/Library/Android/sdk` (git-ignored, created by Task 1).
- Build check after every task: `cd android && ./gradlew -q assembleDebug`. Unit tests: `./gradlew -q testDebugUnitTest`.
- Recording output: H.264 (max long edge 1920, 8 Mbps, 30 fps, keyframe 2 s) + AAC 128 kbps 44.1 kHz stereo in MP4. Written to `<name>.tmp` then renamed to `<name>.mp4` on success.

## File Structure

```
android/settings.gradle.kts, build.gradle.kts, gradle.properties, gradle/libs.versions.toml, gradlew (wrapper)
android/app/build.gradle.kts, proguard-rules.pro
android/app/src/main/AndroidManifest.xml
android/app/src/main/res/values/strings.xml, values-en/strings.xml, xml/file_paths.xml, mipmap/ic_launcher (adaptive)
android/app/src/main/java/com/enzo/registers/
  App.kt                            # Application: notification channel
  MainActivity.kt                   # Compose host, simple nav state (Home | Editor(file))
  ui/theme/Theme.kt
  ui/HomeScreen.kt, HomeViewModel.kt, RecordButton.kt, RecordingRow.kt
  ui/EditorScreen.kt, EditorViewModel.kt, Timeline.kt, ExportSheet.kt
  recording/RecordingState.kt       # object: StateFlow<Boolean> isRecording, lastFile
  recording/RecordingService.kt     # foreground service (mediaProjection|microphone|camera), notification + Stop
  recording/ScreenRecorder.kt       # MediaProjection + VirtualDisplay + MediaCodec(H.264) + MediaMuxer
  recording/AudioCapture.kt         # AudioRecord(mic) + AudioRecord(playback) threads → AudioMixer → AAC encoder
  recording/AudioMixer.kt           # pure: mix(ShortArray, ShortArray): ShortArray
  camera/CameraOverlay.kt           # WindowManager overlay with CameraX PreviewView, draggable
  library/RecordingFile.kt          # naming + isExport, pure helpers
  library/RecordingStore.kt         # list/delete/info/thumbnail
  edit/EditModel.kt                 # pure
  export/ExportPreset.kt            # pure
  export/Exporter.kt                # Media3 Transformer
  export/GallerySaver.kt            # MediaStore
android/app/src/test/java/com/enzo/registers/ EditModelTest.kt, ExportPresetTest.kt, AudioMixerTest.kt, RecordingFileTest.kt
android/scripts/build_release.sh
```

---

### Task 1: Gradle scaffold

**Files:** all build files above, `App.kt`, `MainActivity.kt`, `ui/theme/Theme.kt`, `res/values/strings.xml` (app_name only), placeholder launcher icon, `src/test/.../SmokeTest.kt`.

- [x] **Step 1: `gradle/libs.versions.toml`**

```toml
[versions]
agp = "8.11.1"
kotlin = "2.2.0"
coreKtx = "1.16.0"
activityCompose = "1.10.1"
lifecycle = "2.9.1"
composeBom = "2025.06.01"
media3 = "1.7.1"
camerax = "1.4.2"
junit = "4.13.2"

[libraries]
core-ktx = { group = "androidx.core", name = "core-ktx", version.ref = "coreKtx" }
activity-compose = { group = "androidx.activity", name = "activity-compose", version.ref = "activityCompose" }
lifecycle-runtime-compose = { group = "androidx.lifecycle", name = "lifecycle-runtime-compose", version.ref = "lifecycle" }
lifecycle-viewmodel-compose = { group = "androidx.lifecycle", name = "lifecycle-viewmodel-compose", version.ref = "lifecycle" }
lifecycle-service = { group = "androidx.lifecycle", name = "lifecycle-service", version.ref = "lifecycle" }
compose-bom = { group = "androidx.compose", name = "compose-bom", version.ref = "composeBom" }
compose-ui = { group = "androidx.compose.ui", name = "ui" }
compose-ui-tooling-preview = { group = "androidx.compose.ui", name = "ui-tooling-preview" }
compose-material3 = { group = "androidx.compose.material3", name = "material3" }
compose-material-icons = { group = "androidx.compose.material", name = "material-icons-extended" }
media3-exoplayer = { group = "androidx.media3", name = "media3-exoplayer", version.ref = "media3" }
media3-ui = { group = "androidx.media3", name = "media3-ui", version.ref = "media3" }
media3-transformer = { group = "androidx.media3", name = "media3-transformer", version.ref = "media3" }
media3-effect = { group = "androidx.media3", name = "media3-effect", version.ref = "media3" }
camerax-core = { group = "androidx.camera", name = "camera-core", version.ref = "camerax" }
camerax-camera2 = { group = "androidx.camera", name = "camera-camera2", version.ref = "camerax" }
camerax-lifecycle = { group = "androidx.camera", name = "camera-lifecycle", version.ref = "camerax" }
camerax-view = { group = "androidx.camera", name = "camera-view", version.ref = "camerax" }
junit = { group = "junit", name = "junit", version.ref = "junit" }

[plugins]
android-application = { id = "com.android.application", version.ref = "agp" }
kotlin-android = { id = "org.jetbrains.kotlin.android", version.ref = "kotlin" }
kotlin-compose = { id = "org.jetbrains.kotlin.plugin.compose", version.ref = "kotlin" }
```

- [x] **Step 2: `settings.gradle.kts`, root `build.gradle.kts`, `gradle.properties`**

```kotlin
// settings.gradle.kts
pluginManagement { repositories { google(); mavenCentral(); gradlePluginPortal() } }
dependencyResolutionManagement { repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS); repositories { google(); mavenCentral() } }
rootProject.name = "RegisterS"
include(":app")
```
```kotlin
// build.gradle.kts
plugins {
    alias(libs.plugins.android.application) apply false
    alias(libs.plugins.kotlin.android) apply false
    alias(libs.plugins.kotlin.compose) apply false
}
```
`gradle.properties`: `org.gradle.jvmargs=-Xmx3g`, `android.useAndroidX=true`, `kotlin.code.style=official`, `android.nonTransitiveRClass=true`.

- [x] **Step 3: `app/build.gradle.kts`**

```kotlin
import java.util.Properties
plugins { alias(libs.plugins.android.application); alias(libs.plugins.kotlin.android); alias(libs.plugins.kotlin.compose) }

val keystoreProps = Properties().apply { val f = rootProject.file("keystore.properties"); if (f.exists()) f.inputStream().use { load(it) } }

android {
    namespace = "com.enzo.registers"
    compileSdk = 35
    defaultConfig { applicationId = "com.enzo.registers"; minSdk = 29; targetSdk = 35; versionCode = 1; versionName = "1.0" }
    signingConfigs {
        create("release") {
            if (keystoreProps.isNotEmpty()) {
                storeFile = rootProject.file(keystoreProps["storeFile"] as String)
                storePassword = keystoreProps["storePassword"] as String
                keyAlias = keystoreProps["keyAlias"] as String
                keyPassword = keystoreProps["keyPassword"] as String
            }
        }
    }
    buildTypes {
        release { isMinifyEnabled = true; proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro"); signingConfig = signingConfigs.getByName("release") }
    }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    kotlinOptions { jvmTarget = "17" }
    buildFeatures { compose = true }
}

dependencies {
    implementation(libs.core.ktx); implementation(libs.activity.compose)
    implementation(libs.lifecycle.runtime.compose); implementation(libs.lifecycle.viewmodel.compose); implementation(libs.lifecycle.service)
    implementation(platform(libs.compose.bom)); implementation(libs.compose.ui); implementation(libs.compose.ui.tooling.preview)
    implementation(libs.compose.material3); implementation(libs.compose.material.icons)
    implementation(libs.media3.exoplayer); implementation(libs.media3.ui); implementation(libs.media3.transformer); implementation(libs.media3.effect)
    implementation(libs.camerax.core); implementation(libs.camerax.camera2); implementation(libs.camerax.lifecycle); implementation(libs.camerax.view)
    testImplementation(libs.junit)
}
```

- [x] **Step 4: Manifest** (full, so later tasks only add nothing):

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android">
    <uses-permission android:name="android.permission.RECORD_AUDIO"/>
    <uses-permission android:name="android.permission.CAMERA"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MICROPHONE"/>
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_CAMERA"/>
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW"/>
    <uses-feature android:name="android.hardware.camera.front" android:required="false"/>
    <application android:name=".App" android:label="@string/app_name" android:icon="@mipmap/ic_launcher" android:theme="@android:style/Theme.Material.Light.NoActionBar" android:allowBackup="false">
        <activity android:name=".MainActivity" android:exported="true" android:configChanges="orientation|screenSize|screenLayout|keyboardHidden" android:launchMode="singleTask">
            <intent-filter><action android:name="android.intent.action.MAIN"/><category android:name="android.intent.category.LAUNCHER"/></intent-filter>
        </activity>
        <service android:name=".recording.RecordingService" android:exported="false" android:foregroundServiceType="mediaProjection|microphone|camera"/>
        <provider android:name="androidx.core.content.FileProvider" android:authorities="com.enzo.registers.files" android:exported="false" android:grantUriPermissions="true">
            <meta-data android:name="android.support.FILE_PROVIDER_PATHS" android:resource="@xml/file_paths"/>
        </provider>
    </application>
</manifest>
```
`res/xml/file_paths.xml`: `<paths><external-files-path name="movies" path="Movies/"/></paths>`.

- [x] **Step 5: `App.kt`** creates channel `"recording"` (IMPORTANCE_LOW, name from `@string/notif_channel`). `MainActivity.kt`: `setContent { RegisterSTheme { Text("RegisterS") } }`. `Theme.kt`: Material3 dynamic-less scheme with `primary = Color(0xFFE53935)`. `SmokeTest.kt`: `assertEquals(4, 2 + 2)`.
- [x] **Step 6: Wrapper + build**: `cd android && gradle wrapper --gradle-version 8.14 -q`, write `local.properties`, then `./gradlew -q assembleDebug testDebugUnitTest`. Expected: BUILD SUCCESSFUL; `app/build/outputs/apk/debug/app-debug.apk` exists. If a dependency version does not resolve, bump to the nearest available one printed by Gradle and note it in the commit message.
- [x] **Step 7: Commit** (done; notes: wrapper needed a minimal settings file first under Gradle 9.1; `kotlinOptions` replaced by `kotlin { compilerOptions { jvmTarget } }` DSL; adaptive icon created here as the placeholder; `platforms;android-35` installed via sdkmanager) `git add android && git commit -m "Android: Gradle scaffold with Compose, Media3 and CameraX"`

---

### Task 2: EditModel (pure) + tests

**Files:** `edit/EditModel.kt`, `src/test/.../EditModelTest.kt`

**Interfaces:**
- `data class TimeRange(val start: Double, val end: Double) { val duration get() = end - start }`
- `class EditModel(val duration: Double) { val removed: List<TimeRange>; fun remove(r: TimeRange); fun undo(); val mergedRemoved: List<TimeRange>; val kept: List<TimeRange>; val keptDuration: Double; fun isRemoved(t: Double): Boolean; fun nextKeptStart(after: Double): Double?; companion MIN_SEGMENT = 0.1 }` — immutable-style: `remove`/`undo` return a new `EditModel` (so Compose state updates), i.e. `fun remove(r): EditModel`, `fun undo(): EditModel`.

- [x] **Step 1: Tests**

```kotlin
package com.enzo.registers.edit
import org.junit.Assert.*
import org.junit.Test

class EditModelTest {
    @Test fun noRemovalsKeepsWhole() { val m = EditModel(10.0); assertEquals(listOf(TimeRange(0.0, 10.0)), m.kept); assertEquals(10.0, m.keptDuration, 1e-9) }
    @Test fun singleRemovalSplits() { val m = EditModel(10.0).remove(TimeRange(2.0, 4.0)); assertEquals(listOf(TimeRange(0.0, 2.0), TimeRange(4.0, 10.0)), m.kept) }
    @Test fun overlappingAndAdjacentMerge() {
        val m = EditModel(10.0).remove(TimeRange(5.0, 7.0)).remove(TimeRange(1.0, 3.0)).remove(TimeRange(2.0, 5.0))
        assertEquals(listOf(TimeRange(1.0, 7.0)), m.mergedRemoved); assertEquals(listOf(TimeRange(0.0, 1.0), TimeRange(7.0, 10.0)), m.kept)
    }
    @Test fun clampAndIgnoreEmptyOrInverted() {
        val m = EditModel(10.0).remove(TimeRange(-5.0, 1.0)).remove(TimeRange(9.0, 20.0)).remove(TimeRange(5.0, 5.0)).remove(TimeRange(6.0, 4.0))
        assertEquals(listOf(TimeRange(0.0, 1.0), TimeRange(9.0, 10.0)), m.mergedRemoved)
    }
    @Test fun tinySegmentsDropped() { val m = EditModel(10.0).remove(TimeRange(0.0, 4.0)).remove(TimeRange(4.05, 10.0)); assertTrue(m.kept.isEmpty()); assertEquals(0.0, m.keptDuration, 1e-9) }
    @Test fun undoRemovesLast() {
        var m = EditModel(10.0).remove(TimeRange(1.0, 2.0)).remove(TimeRange(5.0, 6.0)).undo()
        assertEquals(listOf(TimeRange(1.0, 2.0)), m.mergedRemoved); m = m.undo().undo(); assertTrue(m.mergedRemoved.isEmpty())
    }
    @Test fun isRemovedAndNextKeptStart() {
        var m = EditModel(10.0).remove(TimeRange(2.0, 4.0))
        assertTrue(m.isRemoved(3.0)); assertFalse(m.isRemoved(1.0)); assertEquals(4.0, m.nextKeptStart(3.0)!!, 1e-9)
        m = m.remove(TimeRange(8.0, 10.0)); assertNull(m.nextKeptStart(9.0))
    }
}
```

- [x] **Step 2: Run `./gradlew -q testDebugUnitTest` → compile failure.** - [x] **Step 3: Implement**

```kotlin
package com.enzo.registers.edit

data class TimeRange(val start: Double, val end: Double) { val duration: Double get() = end - start }

class EditModel(duration: Double, val removed: List<TimeRange> = emptyList()) {
    val duration: Double = maxOf(0.0, duration)
    companion object { const val MIN_SEGMENT = 0.1 }

    fun remove(r: TimeRange): EditModel {
        val s = r.start.coerceIn(0.0, duration); val e = r.end.coerceIn(0.0, duration)
        return if (e > s) EditModel(duration, removed + TimeRange(s, e)) else this
    }
    fun undo(): EditModel = if (removed.isEmpty()) this else EditModel(duration, removed.dropLast(1))

    val mergedRemoved: List<TimeRange> get() {
        val out = mutableListOf<TimeRange>()
        for (r in removed.sortedBy { it.start }) {
            val last = out.lastOrNull()
            if (last != null && r.start <= last.end) out[out.size - 1] = TimeRange(last.start, maxOf(last.end, r.end)) else out += r
        }
        return out
    }
    val kept: List<TimeRange> get() {
        val out = mutableListOf<TimeRange>(); var cursor = 0.0
        for (r in mergedRemoved) { if (r.start - cursor >= MIN_SEGMENT) out += TimeRange(cursor, r.start); cursor = r.end }
        if (duration - cursor >= MIN_SEGMENT) out += TimeRange(cursor, duration)
        return out
    }
    val keptDuration: Double get() = kept.sumOf { it.duration }
    fun isRemoved(t: Double) = mergedRemoved.any { t >= it.start && t < it.end }
    fun nextKeptStart(after: Double): Double? = if (!isRemoved(after)) after else kept.firstOrNull { it.start > after }?.start
}
```

- [x] **Step 4: Tests pass.** - [x] **Step 5: Commit** `git add android && git commit -m "Android: EditModel with merge/complement logic and tests"` (done; also added a `canUndo` property for the editor)

---

### Task 3: ExportPreset (pure) + tests

**Files:** `export/ExportPreset.kt`, `src/test/.../ExportPresetTest.kt`

**Interfaces:** `enum class ExportPreset(val maxLongEdge: Int?, val videoBitrate: Int?) { ORIGINAL(null, null), MEDIUM(1280, 4_000_000), SMALL(854, 1_500_000); fun outputSize(w: Int, h: Int): Pair<Int, Int>; fun bitrate(sourceBitrate: Int?): Int }` — same rules as iOS: never upscale, even dims, aspect kept (rounded), ORIGINAL bitrate = max(source ?: 0, 8_000_000).

- [x] **Step 1: Tests**

```kotlin
package com.enzo.registers.export
import org.junit.Assert.assertEquals
import org.junit.Test

class ExportPresetTest {
    @Test fun originalKeepsSizeEven() { assertEquals(1178 to 2556, ExportPreset.ORIGINAL.outputSize(1179, 2556)) }
    @Test fun mediumPortrait() { assertEquals(590 to 1280, ExportPreset.MEDIUM.outputSize(1179, 2556)) }
    @Test fun smallLandscape() { assertEquals(854 to 394, ExportPreset.SMALL.outputSize(2556, 1179)) }
    @Test fun neverUpscales() { assertEquals(640 to 480, ExportPreset.MEDIUM.outputSize(640, 480)) }
    @Test fun bitrates() {
        assertEquals(4_000_000, ExportPreset.MEDIUM.bitrate(null)); assertEquals(1_500_000, ExportPreset.SMALL.bitrate(null))
        assertEquals(12_000_000, ExportPreset.ORIGINAL.bitrate(12_000_000)); assertEquals(8_000_000, ExportPreset.ORIGINAL.bitrate(2_000_000))
    }
}
```

- [x] **Step 2: fails.** - [x] **Step 3: Implement**

```kotlin
package com.enzo.registers.export
import kotlin.math.roundToInt

enum class ExportPreset(val maxLongEdge: Int?, val videoBitrate: Int?) {
    ORIGINAL(null, null), MEDIUM(1280, 4_000_000), SMALL(854, 1_500_000);
    fun outputSize(w: Int, h: Int): Pair<Int, Int> {
        var ow = w.toDouble(); var oh = h.toDouble()
        val long = maxOf(ow, oh)
        if (maxLongEdge != null && long > maxLongEdge) { val k = maxLongEdge / long; ow = (ow * k).roundToInt().toDouble(); oh = (oh * k).roundToInt().toDouble() }
        fun even(v: Double): Int { val i = v.roundToInt(); return i - (i % 2) }
        return even(ow) to even(oh)
    }
    fun bitrate(sourceBitrate: Int?): Int = videoBitrate ?: maxOf(sourceBitrate ?: 0, 8_000_000)
}
```

- [x] **Step 4: pass.** - [x] **Step 5: Commit** `git add android && git commit -m "Android: export presets"`

---

### Task 4: AudioMixer (pure) + tests

**Files:** `recording/AudioMixer.kt`, `src/test/.../AudioMixerTest.kt`

**Interfaces:** `object AudioMixer { fun mix(a: ShortArray, b: ShortArray, out: ShortArray, n: Int) }` — `out[i] = clamp(a[i] + b[i])` for `i < n`; missing samples beyond an input's length count as 0.

- [x] **Step 1: Tests**

```kotlin
package com.enzo.registers.recording
import org.junit.Assert.assertArrayEquals
import org.junit.Test

class AudioMixerTest {
    @Test fun sumsAndClips() {
        val a = shortArrayOf(1000, 30000, -30000, 5); val b = shortArrayOf(2000, 10000, -10000)
        val out = ShortArray(4); AudioMixer.mix(a, b, out, 4)
        assertArrayEquals(shortArrayOf(3000, Short.MAX_VALUE, Short.MIN_VALUE, 5), out)
    }
}
```

- [x] **Step 2: fails.** - [x] **Step 3: Implement**

```kotlin
package com.enzo.registers.recording
object AudioMixer {
    fun mix(a: ShortArray, b: ShortArray, out: ShortArray, n: Int) {
        for (i in 0 until n) {
            val s = (if (i < a.size) a[i].toInt() else 0) + (if (i < b.size) b[i].toInt() else 0)
            out[i] = s.coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
        }
    }
}
```

- [x] **Step 4: pass.** - [x] **Step 5: Commit** `git add android && git commit -m "Android: PCM mixer"`

---

### Task 5: RecordingFile + RecordingStore

**Files:** `library/RecordingFile.kt`, `library/RecordingStore.kt`, `src/test/.../RecordingFileTest.kt`

**Interfaces:**
- `object RecordingNames { fun newBase(time: Long = System.currentTimeMillis()): String /* yyyyMMdd-HHmmss */; fun isExport(name: String) = name.contains("-export-"); fun exportName(base: String, time: Long): String /* base-export-HHmmss.mp4 */ }`
- `data class RecordingFile(val file: java.io.File) { val name; val base; val isExport; val createdAt: Long = file.lastModified() }`
- `class RecordingStore(context) { fun dir(): File = context.getExternalFilesDir(Environment.DIRECTORY_MOVIES)!!; fun list(): List<RecordingFile> (mp4 only, newest first; deletes stray `.tmp` older than 1 h); fun delete(f); suspend fun info(f): RecordingInfo(durationMs: Long, sizeBytes: Long, thumbnail: Bitmap?) via MediaMetadataRetriever, cached }`

- [x] **Step 1: Tests**

```kotlin
package com.enzo.registers.library
import org.junit.Assert.*
import org.junit.Test
import java.util.*

class RecordingFileTest {
    @Test fun baseNameFormat() {
        val c = Calendar.getInstance().apply { set(2026, 8, 4, 7, 30, 12) }
        assertEquals("20260904-073012", RecordingNames.newBase(c.timeInMillis))
    }
    @Test fun exportDetection() { assertTrue(RecordingNames.isExport("20260904-073012-export-081500.mp4")); assertFalse(RecordingNames.isExport("20260904-073012.mp4")) }
    @Test fun exportName() {
        val c = Calendar.getInstance().apply { set(2026, 8, 4, 8, 15, 0) }
        assertEquals("20260904-073012-export-081500.mp4", RecordingNames.exportName("20260904-073012", c.timeInMillis))
    }
}
```

- [x] **Step 2: fails.** - [x] **Step 3: Implement** (`SimpleDateFormat("yyyyMMdd-HHmmss", Locale.US)`; store as described; `info` on `Dispatchers.IO`, thumbnail via `retriever.getFrameAtTime(500_000)` scaled to 256 px).
- [x] **Step 4: pass; assembleDebug ok.** - [x] **Step 5: Commit** `git add android && git commit -m "Android: recording file naming and store"` (done; added explicit `kotlinx-coroutines-android` 1.10.2 dependency; `dir()` falls back to internal storage instead of `!!`; added `newTempFile()` and `RecordingNames.baseOf()` helpers)

---

### Task 6: ScreenRecorder + AudioCapture

**Files:** `recording/ScreenRecorder.kt`, `recording/AudioCapture.kt`

**Interfaces:**
- Consumes: `AudioMixer`, `RecordingNames`.
- Produces:
  - `class ScreenRecorder(context, projection: MediaProjection, outFile: File /* .tmp */, micEnabled: Boolean) { fun start(); fun stop(): File /* final .mp4 */ }`
  - `class AudioCapture(projection: MediaProjection, micEnabled: Boolean, onPcm: (ShortArray, Int) -> Unit) { fun start(); fun stop() }` — creates `AudioRecord` for playback capture (`AudioPlaybackCaptureConfiguration.Builder(projection).addMatchingUsage(USAGE_MEDIA/GAME/UNKNOWN)`, 44.1 kHz stereo PCM16) and, if `micEnabled`, an `AudioRecord(MIC, 44100, stereo, PCM16)`; a thread reads 1024-frame chunks from both (mic read is non-blocking with what is available, zero-filled) and emits `AudioMixer.mix` output.
- Video: `MediaCodec.createEncoderByType("video/avc")` with `MediaFormat` (size = `ExportPreset`-style cap of the real display size to 1920 long edge, even; `COLOR_FormatSurface`, 8 Mbps, 30 fps, i-frame interval 2), `createInputSurface()`, `projection.createVirtualDisplay("RegisterS", w, h, dpi, VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR, surface, null, null)`. Drain thread pulls encoder output into `MediaMuxer` (track added on `INFO_OUTPUT_FORMAT_CHANGED`; muxer starts when both video and audio (if any) tracks are added).
- Audio: `MediaCodec` `audio/mp4a-latm` 44.1 kHz stereo 128 kbps fed from `AudioCapture.onPcm`, PTS = `System.nanoTime()/1000 - startUs`.
- `stop()`: signal end of stream on the surface encoder, drain, stop/release encoders, muxer, virtual display, projection; rename `.tmp` → `.mp4`; return the file. If the muxer never started (no frames), delete the file and throw `IllegalStateException("Nessun frame registrato")`.
- Register `projection.registerCallback(onStop → stop())` so the system "stop sharing" chip ends the recording cleanly.

- [x] **Step 1: Implement both classes** following the interface exactly (≈250 lines). Key skeleton for the video drain loop:

```kotlin
private fun drainVideo(endOfStream: Boolean) {
    if (endOfStream) videoEncoder.signalEndOfInputStream()
    val info = MediaCodec.BufferInfo()
    while (true) {
        val idx = videoEncoder.dequeueOutputBuffer(info, 10_000)
        when {
            idx == MediaCodec.INFO_TRY_AGAIN_LATER -> if (!endOfStream) return
            idx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> { videoTrack = muxer.addTrack(videoEncoder.outputFormat); maybeStartMuxer() }
            idx >= 0 -> {
                val buf = videoEncoder.getOutputBuffer(idx)!!
                if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) info.size = 0
                if (info.size > 0 && muxerStarted) { buf.position(info.offset); buf.limit(info.offset + info.size); synchronized(muxer) { muxer.writeSampleData(videoTrack, buf, info) } }
                videoEncoder.releaseOutputBuffer(idx, false)
                if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
            }
        }
    }
}
```
`maybeStartMuxer()` starts the muxer when `videoTrack >= 0 && (!hasAudio || audioTrack >= 0)`. Audio samples encoded before the muxer starts are dropped.

- [x] **Step 2: assembleDebug ok.** - [x] **Step 3: Commit** `git add android && git commit -m "Android: MediaProjection screen recorder with mixed audio"` (done; extras: projection callback registered before createVirtualDisplay (API 34 rule) and forwarded to an `onProjectionStopped` lambda the service supplies; encoder size falls back 1920→1280→854→640 via `findEncoderForFormat`; `KEY_REPEAT_PREVIOUS_FRAME_AFTER`=250 ms so static screens still get frames; bounded EOS drains; muxer starts video-only if no audio track appears within 3 s; sources that fail to init are silence; typed `NoFramesRecordedException`)

---

### Task 7: RecordingService + RecordingState

**Files:** `recording/RecordingState.kt`, `recording/RecordingService.kt`

**Interfaces:**
- `object RecordingState { val isRecording: StateFlow<Boolean>; val lastError: StateFlow<String?>; val finished: SharedFlow<File> }`
- `class RecordingService : Service` with `companion { const val ACTION_START = "start"; const val ACTION_STOP = "stop"; const val EXTRA_RESULT_CODE, EXTRA_RESULT_DATA, EXTRA_MIC, EXTRA_CAMERA; fun start(context, resultCode: Int, data: Intent, mic: Boolean, camera: Boolean); fun stop(context) }`
- `onStartCommand(START)`: `startForeground(1, notification, FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION or (MICROPHONE if mic) or (CAMERA if camera))` — must be called before `getMediaProjection`; then `MediaProjectionManager.getMediaProjection(resultCode, data)`, `ScreenRecorder(...).start()`, `CameraOverlay.show(this)` if camera and `Settings.canDrawOverlays`; `RecordingState.isRecording = true`.
- Notification: channel `"recording"`, small icon `ic_notification` (vector, white circle), title `@string/notif_recording`, action `@string/stop` → `PendingIntent` to the service with `ACTION_STOP`; content intent opens `MainActivity`.
- `ACTION_STOP` / projection stopped / `onDestroy`: `recorder.stop()` → emit `finished(file)`, hide overlay, `stopForeground(STOP_FOREGROUND_REMOVE)`, `stopSelf()`; on exception set `lastError` (message shown by Home).

- [x] **Step 1: Implement.** - [x] **Step 2: assembleDebug ok.** - [x] **Step 3: Commit** `git add android && git commit -m "Android: foreground recording service with stop notification"` (done; service already extends `LifecycleService`; `recorder.stop()` runs on Dispatchers.IO so the main thread is never blocked; FGS microphone/camera types are only added when the runtime permission is actually granted (API 34 throws otherwise); `ic_notification` + `stop`/`notif_recording`/`no_frames` strings added here)

---

### Task 8: CameraOverlay

**Files:** `camera/CameraOverlay.kt`

**Interfaces:** `object CameraOverlay { fun show(service: LifecycleService); fun hide() }`

- `WindowManager.addView(view, LayoutParams(160dp, 213dp, TYPE_APPLICATION_OVERLAY, FLAG_NOT_FOCUSABLE or FLAG_LAYOUT_NO_LIMITS, TRANSLUCENT))`, gravity TOP|START, initial position (16dp, 120dp).
- View: `FrameLayout` with rounded `outlineProvider` + `clipToOutline`, containing a CameraX `PreviewView` (`implementationMode = COMPATIBLE`, `scaleType = FILL_CENTER`); `ProcessCameraProvider.getInstance(service)` → `bindToLifecycle(service, CameraSelector.DEFAULT_FRONT_CAMERA, Preview)`; the service extends `LifecycleService` so the camera stops on destroy.
- Drag: `setOnTouchListener` tracking `ACTION_DOWN`/`MOVE` deltas → `params.x/y` + `updateViewLayout`.
- `hide()`: `cameraProvider.unbindAll()`, `removeView`.

- [x] **Step 1: Implement; make `RecordingService` extend `LifecycleService` (Task 7) if not already.** - [x] **Step 2: assembleDebug ok.** - [x] **Step 3: Commit** `git add android && git commit -m "Android: draggable front camera overlay"`

---

### Task 9: Home screen

**Files:** `ui/HomeScreen.kt`, `ui/HomeViewModel.kt`, `ui/RecordButton.kt`, `ui/RecordingRow.kt`, `MainActivity.kt` (nav state), `res/values/strings.xml` (all strings, Italian), `res/values-en/strings.xml`

**Interfaces:**
- `class HomeViewModel(app: Application) : AndroidViewModel { val store = RecordingStore(app); val recordings: StateFlow<List<RecordingFile>>; val isRecording: StateFlow<Boolean> = RecordingState.isRecording; var micEnabled/cameraEnabled: MutableStateFlow<Boolean> (persisted in SharedPreferences "prefs"); fun reload(); fun delete(f) }`
- `HomeScreen(vm, onOpen: (RecordingFile) -> Unit)` — Compose:
  - `RecordButton(isRecording, onClick)` 120 dp circle (red filled / stop square), haptic.
  - Caption: `@string/tap_to_record` / `@string/recording_in_progress`.
  - Two `FilterChip`-style toggles with icons: `@string/microphone`, `@string/front_camera`.
  - `LazyColumn` of `RecordingRow` (thumbnail 64 dp, date, `mm:ss · 12.3 MB`, "export" tag), swipe-to-dismiss delete, tap → `onOpen`; empty state `@string/empty_list`.
  - Start flow inside the screen (needs Activity APIs): `rememberLauncherForActivityResult(RequestMultiplePermissions)` for `RECORD_AUDIO` (when mic), `CAMERA` (when camera), `POST_NOTIFICATIONS` (33+); if camera and `!Settings.canDrawOverlays` → launch `ACTION_MANAGE_OVERLAY_PERMISSION` intent and return; then `rememberLauncherForActivityResult(StartActivityForResult)` with `MediaProjectionManager.createScreenCaptureIntent()` → on `RESULT_OK` `RecordingService.start(ctx, resultCode, data, mic, camera)`. Stop → `RecordingService.stop(ctx)`.
  - Collect `RecordingState.finished` → `vm.reload()`; `RecordingState.lastError` → `Snackbar`. Free space check (`StatFs` < 500 MB → dialog `@string/low_space`).
- `MainActivity`: `var screen by remember { mutableStateOf<Screen>(Screen.Home) }` where `sealed interface Screen { object Home; data class Editor(val file: RecordingFile) }`; `BackHandler` from Editor → Home.

- [x] **Step 1: strings.xml (it)** — keys: app_name, record, stop, microphone, front_camera, tap_to_record, recording_in_progress, empty_list ("Nessuna registrazione. Tocca il tasto rosso per iniziare."), delete, notif_channel, notif_recording ("Registrazione schermo in corso"), remove ("Rimuovi"), undo ("Annulla"), export ("Esporta"), compress ("Comprimi"), save_to_gallery ("Salva in Galleria"), saved ("Salvato in Galleria"), share ("Condividi"), quality_original ("Originale"), quality_medium ("Media (720p)"), quality_small ("Piccola (480p)"), quality_original_sub, quality_medium_sub, quality_small_sub, final_duration ("Durata finale"), exporting ("Esportazione in corso…"), export_error, retry, low_space ("Spazio insufficiente: libera almeno 500 MB."), overlay_needed ("Per la finestra camera concedi 'Mostra sopra altre app'."), mic_denied, camera_denied, no_frames. `values-en` with English equivalents.
- [x] **Step 2: Implement the screen, view model, button, row, nav.**
- [x] **Step 3: Install on the emulator or a connected device (`./gradlew installDebug`), record 10 s with mic, check the notification stop, verify the file appears.**
- [x] **Step 4: Commit** `git add android && git commit -m "Android: home screen with record flow, toggles and list"` (done; verified on the Pixel_7 emulator (API 34, `-gpu swiftshader_indirect` — the default host GPU mode crashes QEMU when the VirtualDisplay is created): 85 s recording, stop via notification action, file listed with thumbnail/duration/size; ffprobe: H.264 864x1920 + AAC 44.1 kHz stereo. Decisions: RECORD_AUDIO is also requested at REC time when not yet granted because internal-audio capture needs it (denied → silent recording); toggles are disabled while recording; no top bar (spec: "nothing else"); Home reloads on ON_RESUME and on `RecordingState.finished`)

---

### Task 10: Editor screen

**Files:** `ui/EditorScreen.kt`, `ui/EditorViewModel.kt`, `ui/Timeline.kt`

**Interfaces:**
- Consumes: `EditModel`, `TimeRange`, `RecordingFile`, `RecordingStore.info`.
- Produces: `class EditorViewModel(app, val file: RecordingFile) : AndroidViewModel { val player: ExoPlayer; val model: StateFlow<EditModel>; val selection: StateFlow<TimeRange>; val positionSec: StateFlow<Double>; val isPlaying: StateFlow<Boolean>; val thumbnails: StateFlow<List<Bitmap>>; fun load(); fun togglePlay(); fun seek(t: Double); fun setSelection(r: TimeRange); fun removeSelection(); fun undo(); val canUndo: Boolean }` (factory via `viewModel(factory = ...)`).
- Skip rule: a 50 ms polling coroutine reads `player.currentPosition/1000.0`; if `model.isRemoved(t)` → `seek(model.nextKeptStart(t) ?: duration)` and pause at end.
- Thumbnails: 16 frames via `MediaMetadataRetriever.getScaledFrameAtTime(us, OPTION_CLOSEST_SYNC, 160, 160)` on `Dispatchers.IO`.
- `Timeline(model, selection, position, thumbnails, onSeek, onSelectionChange)` — `Canvas` 72 dp: thumbnails drawn side by side (`drawImage` scaled), removed ranges gray 60 % with diagonal hatch, selection red-outlined with two 14 dp handles, playhead 2 dp white; `pointerInput` drag: if the press is within 24 dp of a handle → move that handle (min width 0.2 s, clamped) else scrub.
- Screen layout: `PlayerView` (`AndroidView`, `useController = false`) `Modifier.aspectRatio(w/h)`; row: play/pause icon button, `mm:ss / mm:ss`, spacer, `Durata finale mm:ss`; `Timeline`; row: `Button(Rimuovi, Icons.Default.ContentCut)`, `OutlinedButton(Annulla)` enabled = canUndo, spacer, `Button(Esporta)` → `ExportSheet(file, kept)`. TopAppBar with back arrow and file date.

- [x] **Step 1: Implement.** - [x] **Step 2: Install; open a recording, remove two ranges, verify skipping and undo.** - [x] **Step 3: Commit** `git add android && git commit -m "Android: editor with timeline, multi-range removal and skipping playback"` (done; verified on the emulator: two ranges removed, undo, playback skips both ranges, scrub-while-playing skips. Deviations: the player fills the remaining height (`weight(1f)`, RESIZE_MODE_FIT) instead of `aspectRatio` so the timeline always stays on screen for portrait videos; handle-vs-scrub is decided from the press position via `awaitEachGesture` (detectDragGestures reports the post-slop position, which missed the 24 dp grab); `Modifier.systemGestureExclusion()` on the timeline so the t=0 handle is draggable with gesture navigation; the EditorViewModel is scoped to the editor visit with a per-screen `ViewModelStoreOwner` so the player is released on back)

---

### Task 11: Exporter, ExportSheet, GallerySaver, share

**Files:** `export/Exporter.kt`, `export/GallerySaver.kt`, `ui/ExportSheet.kt`; modify `ui/RecordingRow.kt` (long-press menu "Comprimi" → `ExportSheet(file, kept = [0,duration])`, "Elimina").

**Interfaces:**
- `class Exporter(context) { fun export(file: RecordingFile, kept: List<TimeRange>, preset: ExportPreset, onProgress: (Float) -> Unit): Flow<Result<File>> }` — implemented with `callbackFlow`: build `Composition` of `EditedMediaItemSequence(kept.map { EditedMediaItem.Builder(MediaItem.Builder().setUri(file.file.toUri()).setClippingConfiguration(ClippingConfiguration.Builder().setStartPositionMs((it.start*1000).toLong()).setEndPositionMs((it.end*1000).toLong()).build()).build()).setEffects(Effects(listOf(), listOf(Presentation.createForWidthAndHeight(w, h, LAYOUT_SCALE_TO_FIT)))).build() })`; `Transformer.Builder(context).setVideoMimeType(MimeTypes.VIDEO_H264).setAudioMimeType(MimeTypes.AUDIO_AAC).setEncoderFactory(DefaultEncoderFactory.Builder(context).setRequestedVideoEncoderSettings(VideoEncoderSettings.Builder().setBitrate(preset.bitrate(srcBitrate)).build()).build()).addListener(...)`; output `dir/RecordingNames.exportName(base, now)`; progress polled every 200 ms with `transformer.getProgress(ProgressHolder())`. Source size/bitrate from `MediaMetadataRetriever` (`METADATA_KEY_VIDEO_WIDTH/HEIGHT/BITRATE`, honoring `METADATA_KEY_VIDEO_ROTATION`). For `ORIGINAL` skip the `Presentation` effect. Cancel via `transformer.cancel()` on flow close.
- `object GallerySaver { suspend fun save(context, file: File): Uri }` — `MediaStore.Video.Media` insert into `Movies/RegisterS` with `IS_PENDING` then copy stream, clear pending.
- Share: `Intent.ACTION_SEND` with `FileProvider.getUriForFile(ctx, "com.enzo.registers.files", file)`, `video/mp4`, `FLAG_GRANT_READ_URI_PERMISSION`.
- `ExportSheet(file, kept, onDismiss)` — `ModalBottomSheet`: three `RadioButton` rows (title + subtitle), estimated size line, `Button(Esporta)`; then `LinearProgressIndicator` + `Esportazione in corso…`; on success buttons `Salva in Galleria` (→ snackbar `Salvato in Galleria`) and `Condividi`; on failure `Errore` text + `Riprova`.

- [x] **Step 1: Implement.** - [x] **Step 2: Install; export each preset; check sizes with `adb shell ls -l /sdcard/Android/data/com.enzo.registers/files/Movies`; save to gallery; share to another app.** - [x] **Step 3: Commit** `git add android && git commit -m "Android: Transformer exporter with presets, gallery save and share"` (done; verified on the emulator: Medium from the editor with one removed range (68.4 s, 576x1280, 5.8 MB), Original and Small via long-press "Comprimi" (10.3 MB / 5.0 MB), MediaStore row in Movies/RegisterS, share chooser. Deviations: `export()` returns `Flow<ExportState>` (Progress/Done/Failed) instead of a callback + `Result`; source size/bitrate/rotation read inside the exporter; the flow runs on Dispatchers.Main because Transformer must be created and polled on a Looper thread; zero-length kept ranges fall back to the whole file; success is announced through `RecordingState.finished` so the Home list refreshes; "Salvato in Galleria" is a Toast)

---

### Task 12: Icon, release signing, build script

**Files:** `res/mipmap-anydpi-v26/ic_launcher.xml` (+ `ic_launcher_round.xml`), `res/drawable/ic_launcher_foreground.xml` (vector: white ring + red circle), `res/values/ic_launcher_background.xml` (`#1C1C1E`), `res/drawable/ic_notification.xml`, `android/scripts/build_release.sh`, `docs/testing.md` (add Android checklist).

- [x] **Step 1: `build_release.sh`**

```bash
#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
KS="$HOME/.android/registers-release.jks"
if [ ! -f "$KS" ]; then
  PW="$(openssl rand -base64 24)"
  keytool -genkeypair -v -keystore "$KS" -alias registers -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "$PW" -keypass "$PW" -dname "CN=RegisterS, O=enzo cocca, C=IT" >/dev/null
  printf 'storeFile=%s\nstorePassword=%s\nkeyAlias=registers\nkeyPassword=%s\n' "$KS" "$PW" "$PW" > keystore.properties
  chmod 600 keystore.properties
fi
[ -f local.properties ] || echo "sdk.dir=$HOME/Library/Android/sdk" > local.properties
./gradlew -q assembleRelease
APK=app/build/outputs/apk/release/app-release.apk
echo "APK: $APK ($(du -h "$APK" | cut -f1))"
if "$HOME/Library/Android/sdk/platform-tools/adb" get-state >/dev/null 2>&1; then
  "$HOME/Library/Android/sdk/platform-tools/adb" install -r "$APK" && echo "Installed on connected device"
fi
```

- [x] **Step 2: Run it; verify `app-release.apk` exists and is signed (`apksigner verify --print-certs`).**
- [x] **Step 3: Commit** `git add android docs && git commit -m "Android: launcher icon, release signing and build script"` (done; the adaptive icon and `ic_notification` were created in Tasks 1/7; the checklist lives in `docs/testing-android.md` (per the worker instructions) instead of `docs/testing.md`; `build_release.sh` also regenerates the keystore if `keystore.properties` is missing, uses `$JAVA_HOME/bin/keytool` and honours `ANDROID_HOME`; release APK 5.0 MB, `apksigner verify --print-certs` → CN=RegisterS)
