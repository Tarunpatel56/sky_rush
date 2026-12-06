package com.skyrush.sky_rush

import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.SoundPool
import android.os.Build
import android.os.Bundle
import android.util.Log
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailability
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.api.CommonStatusCodes
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    private var sfxPool: SoundPool? = null
    private val sfxSoundIds = ConcurrentHashMap<String, Int>()
    private val loadedSoundIds = ConcurrentHashMap.newKeySet<Int>()
    private val activeStreamIds = ConcurrentHashMap.newKeySet<Int>()
    private val sfxLoaderExecutor = Executors.newSingleThreadExecutor()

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

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        try {
            PlayGamesSdk.initialize(applicationContext)
        } catch (e: Exception) {
            Log.w(
                "SkyRushAuth",
                "PlayGamesSdk.initialize failed: ${e.javaClass.simpleName}: ${e.message}",
            )
        }
    }

    private fun readSigningSha1(): String {
        return try {
            @Suppress("DEPRECATION")
            val signatures = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val pkgInfo = packageManager.getPackageInfo(
                    packageName,
                    PackageManager.GET_SIGNING_CERTIFICATES,
                )
                val signingInfo = pkgInfo.signingInfo
                if (signingInfo == null) {
                    null
                } else if (signingInfo.hasMultipleSigners()) {
                    signingInfo.apkContentsSigners
                } else {
                    signingInfo.signingCertificateHistory
                }
            } else {
                val pkgInfo = packageManager.getPackageInfo(
                    packageName,
                    PackageManager.GET_SIGNATURES,
                )
                pkgInfo.signatures
            }
            val certBytes = signatures?.firstOrNull()?.toByteArray() ?: return ""
            val digest = MessageDigest.getInstance("SHA-1").digest(certBytes)
            digest.joinToString(":") { b -> "%02X".format(b) }
        } catch (_: Exception) {
            ""
        }
    }

    private data class PlayGamesPackageProbe(
        val status: String,
        val installedFlag: Boolean?,
        val versionName: String,
    )

    private fun inspectPlayGamesPackage(gmsCode: Int): PlayGamesPackageProbe {
        return try {
            @Suppress("DEPRECATION")
            val pkgInfo = packageManager.getPackageInfo(
                "com.google.android.play.games",
                0,
            )
            val enabled = pkgInfo.applicationInfo?.enabled != false
            val ver = pkgInfo.versionName ?: ""
            if (enabled) {
                PlayGamesPackageProbe("installed", true, ver)
            } else {
                PlayGamesPackageProbe("disabled", false, ver)
            }
        } catch (_: SecurityException) {
            PlayGamesPackageProbe("visibility_restricted", null, "")
        } catch (_: PackageManager.NameNotFoundException) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                // Confirm Android 11+ <queries> package visibility is active via GMS lookup
                val canQueryGms = try {
                    @Suppress("DEPRECATION")
                    packageManager.getPackageInfo("com.google.android.gms", 0)
                    true
                } catch (_: SecurityException) {
                    false
                } catch (_: PackageManager.NameNotFoundException) {
                    false
                } catch (_: Exception) {
                    false
                }
                if (gmsCode == ConnectionResult.SUCCESS && !canQueryGms) {
                    return PlayGamesPackageProbe("visibility_restricted", null, "")
                }
                if (gmsCode != ConnectionResult.SUCCESS) {
                    return PlayGamesPackageProbe("unknown", null, "")
                }
            }
            PlayGamesPackageProbe("missing", false, "")
        } catch (_: Exception) {
            PlayGamesPackageProbe("unknown", null, "")
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.skyrush.sky_rush/app_config",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAdmobAppId" -> {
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
                }

                "getPlayGamesDiagnostics" -> {
                    try {
                        @Suppress("DEPRECATION")
                        val appInfo = packageManager.getApplicationInfo(
                            packageName,
                            PackageManager.GET_META_DATA,
                        )
                        val rawGamesAppId = appInfo.metaData
                            ?.getString("com.google.android.gms.games.APP_ID")
                            ?: ""
                        val gmsCode = GoogleApiAvailability.getInstance()
                            .isGooglePlayServicesAvailable(this)
                        val gmsLabel = GoogleApiAvailability.getInstance()
                            .getErrorString(gmsCode)
                        val signingSha1 = readSigningSha1()
                        val pkgProbe = inspectPlayGamesPackage(gmsCode)

                        val basePayload = hashMapOf<String, Any?>(
                            "packageName" to packageName,
                            "manifestAppId" to rawGamesAppId,
                            "signingSha1" to signingSha1,
                            "gmsAvailabilityCode" to gmsCode,
                            "gmsAvailabilityLabel" to gmsLabel,
                            "playGamesAppStatus" to pkgProbe.status,
                            "playGamesAppVersion" to pkgProbe.versionName,
                            "playGamesAppInstalled" to pkgProbe.installedFlag,
                        )

                        if (gmsCode != ConnectionResult.SUCCESS) {
                            basePayload["nativeIsAuthenticated"] = false
                            basePayload["nativeStatus"] = "GMS_UNAVAILABLE"
                            Log.i(
                                "SkyRushAuth",
                                "GPGS diag pkg=$packageName appId=$rawGamesAppId sha1=$signingSha1 " +
                                    "gms=$gmsLabel($gmsCode) pgaStatus=${pkgProbe.status} " +
                                    "native=GMS_UNAVAILABLE",
                            )
                            result.success(basePayload)
                            return@setMethodCallHandler
                        }

                        PlayGames.getGamesSignInClient(this)
                            .isAuthenticated
                            .addOnCompleteListener { task ->
                                if (task.isSuccessful) {
                                    val authed = task.result?.isAuthenticated == true
                                    basePayload["nativeIsAuthenticated"] = authed
                                    basePayload["nativeStatus"] =
                                        if (authed) "AUTHENTICATED" else "NOT_AUTHENTICATED"
                                } else {
                                    val ex = task.exception
                                    val statusCode = (ex as? ApiException)?.statusCode
                                    val statusName = statusCode?.let {
                                        CommonStatusCodes.getStatusCodeString(it)
                                    }
                                    basePayload["nativeIsAuthenticated"] = false
                                    basePayload["nativeStatus"] = statusName ?: "TASK_FAILED"
                                    basePayload["nativeStatusCode"] = statusCode
                                    basePayload["nativeErrorSummary"] =
                                        "${ex?.javaClass?.simpleName ?: "Unknown"}: ${ex?.message ?: ""}"
                                }
                                Log.i(
                                    "SkyRushAuth",
                                    "GPGS diag pkg=$packageName appId=$rawGamesAppId sha1=$signingSha1 " +
                                        "gms=$gmsLabel($gmsCode) pgaStatus=${pkgProbe.status} " +
                                        "native=${basePayload["nativeStatus"]}",
                                )
                                result.success(basePayload)
                            }
                    } catch (e: Exception) {
                        result.error("DIAG_ERROR", e.message, null)
                    }
                }

                else -> result.notImplemented()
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
        stopAllActiveStreams()
        sfxLoaderExecutor.shutdownNow()
        loadedSoundIds.clear()
        sfxSoundIds.clear()
        sfxPool?.release()
        sfxPool = null
        super.onDestroy()
    }
}
