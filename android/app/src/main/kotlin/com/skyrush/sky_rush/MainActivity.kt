package com.skyrush.sky_rush

import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.SoundPool
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var sfxPool: SoundPool? = null
    private val sfxSoundIds = ConcurrentHashMap<String, Int>()
    private val loadedSoundIds = ConcurrentHashMap.newKeySet<Int>()
    private val activeStreamIds = ConcurrentHashMap.newKeySet<Int>()
    private val sfxLoaderExecutor = Executors.newSingleThreadExecutor()
    private var playGamesBridge: PlayGamesBridge? = null

    private fun stopAllActiveStreams() {
        val pool = sfxPool ?: return
        val snapshot = activeStreamIds.toList()
        activeStreamIds.clear()
        for (streamId in snapshot) {
            try {
                pool.stop(streamId)
            } catch (_: Exception) {
            }
        }
    }

    private fun ensureSfxPool(): SoundPool {
        sfxPool?.let { return it }
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_GAME)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        return SoundPool.Builder()
            .setMaxStreams(16)
            .setAudioAttributes(attrs)
            .build()
            .also { pool ->
                pool.setOnLoadCompleteListener { _, sampleId, status ->
                    if (status == 0) {
                        loadedSoundIds.add(sampleId)
                    }
                }
                sfxPool = pool
            }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.skyrush.sky_rush/app_config",
        ).setMethodCallHandler { call, result ->
            if (call.method == "getAdmobAppId") {
                try {
                    @Suppress("DEPRECATION")
                    val appInfo = packageManager.getApplicationInfo(
                        packageName,
                        PackageManager.GET_META_DATA,
                    )
                    val appId = appInfo.metaData
                        ?.getString("com.google.android.gms.ads.APPLICATION_ID")
                    result.success(appId)
                } catch (e: Exception) {
                    result.error("MANIFEST_READ_ERROR", e.message, null)
                }
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.skyrush.sky_rush/sfx",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "preloadAll" -> {
                    val paths = call.argument<List<String>>("assets") ?: emptyList()
                    val pool = ensureSfxPool()
                    val loader = FlutterInjector.instance().flutterLoader()
                    val appAssets = applicationContext.assets
                    sfxLoaderExecutor.execute {
                        for (relPath in paths) {
                            if (sfxSoundIds.containsKey(relPath)) continue
                            try {
                                val assetKey = loader.getLookupKeyForAsset("assets/$relPath")
                                val sid = try {
                                    appAssets.openFd(assetKey).use { afd ->
                                        pool.load(afd, 1)
                                    }
                                } catch (_: Exception) {
                                    // Compressed asset fallback (e.g., Play Store split APK)
                                    val safeName = relPath.replace('/', '_')
                                    val cacheFile = File(cacheDir, "sfx_$safeName")
                                    if (!cacheFile.exists() || cacheFile.length() == 0L) {
                                        appAssets.open(assetKey).use { input ->
                                            cacheFile.outputStream().use { output ->
                                                input.copyTo(output)
                                            }
                                        }
                                    }
                                    pool.load(cacheFile.absolutePath, 1)
                                }
                                if (sid > 0) {
                                    sfxSoundIds[relPath] = sid
                                }
                            } catch (_: Exception) {
                                // Ignore missing optional asset cleanly
                            }
                        }
                    }
                    result.success(true)
                }

                "play" -> {
                    val relPath = call.argument<String>("asset")
                    val volume = (call.argument<Double>("volume") ?: 0.75)
                        .toFloat()
                        .coerceIn(0f, 1f)
                    val pool = sfxPool
                    val sid = if (relPath != null) sfxSoundIds[relPath] else null
                    if (pool != null && sid != null && loadedSoundIds.contains(sid)) {
                        val streamId = pool.play(sid, volume, volume, 1, 0, 1.0f)
                        if (streamId != 0) {
                            if (activeStreamIds.size > 48) {
                                activeStreamIds.clear()
                            }
                            activeStreamIds.add(streamId)
                        }
                        result.success(streamId != 0)
                    } else {
                        result.success(false)
                    }
                }

                "stopAll" -> {
                    // Stop currently playing SFX streams cleanly without autoPause().
                    stopAllActiveStreams()
                    result.success(true)
                }

                else -> result.notImplemented()
            }
        }

        val gamesBridge = PlayGamesBridge(this).also { playGamesBridge = it }
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.skyrush.sky_rush/play_games",
        ).setMethodCallHandler(gamesBridge)
    }

    override fun onPause() {
        stopAllActiveStreams()
        super.onPause()
    }

    override fun onStop() {
        stopAllActiveStreams()
        super.onStop()
    }

    override fun onDestroy() {
        playGamesBridge?.dispose()
        playGamesBridge = null
        stopAllActiveStreams()
        sfxLoaderExecutor.shutdownNow()
        loadedSoundIds.clear()
        sfxSoundIds.clear()
        sfxPool?.release()
        sfxPool = null
        super.onDestroy()
    }
}
