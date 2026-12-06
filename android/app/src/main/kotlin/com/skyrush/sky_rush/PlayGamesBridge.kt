package com.skyrush.sky_rush

import android.app.Activity
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.BitmapDrawable
import android.graphics.drawable.Drawable
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.util.Base64
import com.google.android.gms.common.api.ApiException
import com.google.android.gms.common.images.ImageManager
import com.google.android.gms.games.LeaderboardsClient
import com.google.android.gms.games.PageDirection
import com.google.android.gms.games.PlayGames
import com.google.android.gms.games.PlayGamesSdk
import com.google.android.gms.games.Player
import com.google.android.gms.games.leaderboard.LeaderboardScore
import com.google.android.gms.games.leaderboard.LeaderboardVariant
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.Collections
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Native Google Play Games Services v2 bridge for authentication, current player
 * profile & avatar resolution, score submission, Top 100 pagination, and personal rank lookup.
 */
class PlayGamesBridge(private val activity: Activity) : MethodChannel.MethodCallHandler {
    private val appContext: Context = activity.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val avatarCache = ConcurrentHashMap<String, String>()
    private val activeImageListeners: MutableSet<ImageManager.OnImageLoadedListener> =
        Collections.synchronizedSet(mutableSetOf())
    private var sdkInitialized = false

    private data class RawScoreSnapshot(
        val playerId: String,
        val displayName: String,
        val rank: Int,
        val displayRank: String,
        val score: Long,
        val formattedScore: String,
        val avatarUri: Uri?,
    )

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getConfigStatus" -> {
                result.success(
                    mapOf(
                        "configured" to isConfigured(),
                        "hasNetwork" to hasNetworkConnection(),
                    ),
                )
            }

            "checkAuthStatus" -> checkAuthStatus(result)
            "signIn" -> signIn(result)
            "submitScore" -> {
                val score = (call.argument<Number>("score"))?.toLong() ?: -1L
                val timeSpan = call.argument<String>("timeSpan") ?: "allTime"
                submitScore(score, timeSpan, result)
            }

            "loadLeaderboard" -> {
                val timeSpan = call.argument<String>("timeSpan") ?: "allTime"
                val limit = (call.argument<Number>("limit")?.toInt() ?: 100).coerceIn(1, 100)
                val forceReload = call.argument<Boolean>("forceReload") ?: false
                loadLeaderboard(timeSpan, limit, forceReload, result)
            }

            else -> result.notImplemented()
        }
    }

    private fun isConfigured(): Boolean {
        val appId = safeString(R.string.play_games_app_id)
        val leaderboardId = safeString(R.string.leaderboard_global_all_time_id)
        return appId.isNotEmpty() &&
            appId.all { it.isDigit() } &&
            leaderboardId.isNotEmpty() &&
            !leaderboardId.startsWith("REPLACE_WITH", ignoreCase = true)
    }

    private fun leaderboardIdForSpan(timeSpan: String): String {
        val primary = safeString(R.string.leaderboard_global_all_time_id)
        return when (timeSpan) {
            "daily" -> safeString(R.string.leaderboard_global_daily_id).ifEmpty { primary }
            "weekly" -> safeString(R.string.leaderboard_global_weekly_id).ifEmpty { primary }
            else -> primary
        }
    }

    private fun spanConstant(timeSpan: String): Int {
        return when (timeSpan) {
            "daily" -> LeaderboardVariant.TIME_SPAN_DAILY
            "weekly" -> LeaderboardVariant.TIME_SPAN_WEEKLY
            else -> LeaderboardVariant.TIME_SPAN_ALL_TIME
        }
    }

    private fun safeString(resId: Int): String {
        return try {
            appContext.getString(resId).trim()
        } catch (_: Exception) {
            ""
        }
    }

    private fun ensureSdkInitialized(): Boolean {
        if (!isConfigured()) return false
        if (!sdkInitialized) {
            PlayGamesSdk.initialize(appContext)
            sdkInitialized = true
        }
        return true
    }

    private fun hasNetworkConnection(): Boolean {
        return try {
            val cm = appContext.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
                ?: return false
            val network = cm.activeNetwork ?: return false
            val caps = cm.getNetworkCapabilities(network) ?: return false
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET)
        } catch (_: Exception) {
            false
        }
    }

    private fun checkAuthStatus(result: MethodChannel.Result) {
        if (!ensureSdkInitialized()) {
            result.success(
                mapOf(
                    "configured" to false,
                    "isAuthenticated" to false,
                    "hasNetwork" to hasNetworkConnection(),
                ),
            )
            return
        }

        PlayGames.getGamesSignInClient(activity).isAuthenticated
            .addOnSuccessListener { authResult ->
                if (!authResult.isAuthenticated) {
                    result.success(
                        mapOf(
                            "configured" to true,
                            "isAuthenticated" to false,
                            "hasNetwork" to hasNetworkConnection(),
                        ),
                    )
                } else {
                    fetchCurrentPlayerProfile(result)
                }
            }
            .addOnFailureListener { err ->
                result.success(
                    mapOf(
                        "configured" to true,
                        "isAuthenticated" to false,
                        "hasNetwork" to hasNetworkConnection(),
                        "errorMessage" to (err.localizedMessage ?: "Auth check failed"),
                    ),
                )
            }
    }

    private fun signIn(result: MethodChannel.Result) {
        if (!ensureSdkInitialized()) {
            result.success(
                mapOf(
                    "configured" to false,
                    "isAuthenticated" to false,
                    "errorCode" to "not_configured",
                    "errorMessage" to "Google Play Games Services is not configured yet.",
                ),
            )
            return
        }

        PlayGames.getGamesSignInClient(activity).signIn()
            .addOnSuccessListener { authResult ->
                if (authResult.isAuthenticated) {
                    fetchCurrentPlayerProfile(result)
                } else {
                    result.success(
                        mapOf(
                            "configured" to true,
                            "isAuthenticated" to false,
                            "cancelled" to true,
                            "errorCode" to "cancelled",
                            "errorMessage" to "Google Play Games sign-in was cancelled or incomplete.",
                        ),
                    )
                }
            }
            .addOnFailureListener { err ->
                val code = (err as? ApiException)?.statusCode?.toString() ?: "sign_in_failed"
                result.success(
                    mapOf(
                        "configured" to true,
                        "isAuthenticated" to false,
                        "hasNetwork" to hasNetworkConnection(),
                        "errorCode" to code,
                        "errorMessage" to (err.localizedMessage ?: "Google Play Games sign-in failed."),
                    ),
                )
            }
    }

    private fun fetchCurrentPlayerProfile(result: MethodChannel.Result) {
        PlayGames.getPlayersClient(activity).currentPlayer
            .addOnSuccessListener { player: Player ->
                val uri = player.iconImageUri ?: player.hiResImageUri
                resolveAvatarBase64(uri) { base64 ->
                    result.success(
                        mapOf(
                            "configured" to true,
                            "isAuthenticated" to true,
                            "hasNetwork" to hasNetworkConnection(),
                            "playerId" to player.playerId,
                            "displayName" to player.displayName,
                            "avatarBase64" to base64,
                        ),
                    )
                }
            }
            .addOnFailureListener { err ->
                result.success(
                    mapOf(
                        "configured" to true,
                        "isAuthenticated" to true,
                        "hasNetwork" to hasNetworkConnection(),
                        "errorCode" to "player_profile_failed",
                        "errorMessage" to (err.localizedMessage ?: "Unable to fetch player profile."),
                    ),
                )
            }
    }

    private fun submitScore(score: Long, timeSpan: String, result: MethodChannel.Result) {
        if (score <= 0L) {
            result.success(mapOf("submitted" to false, "errorCode" to "invalid_score"))
            return
        }
        if (!ensureSdkInitialized()) {
            result.success(
                mapOf(
                    "submitted" to false,
                    "configured" to false,
                    "errorCode" to "not_configured",
                ),
            )
            return
        }
        if (!hasNetworkConnection()) {
            result.success(
                mapOf(
                    "submitted" to false,
                    "configured" to true,
                    "offline" to true,
                    "errorCode" to "offline",
                ),
            )
            return
        }

        val leaderboardId = leaderboardIdForSpan(timeSpan)
        PlayGames.getGamesSignInClient(activity).isAuthenticated
            .addOnSuccessListener { auth ->
                if (!auth.isAuthenticated) {
                    result.success(
                        mapOf(
                            "submitted" to false,
                            "configured" to true,
                            "unauthenticated" to true,
                            "errorCode" to "unauthenticated",
                        ),
                    )
                    return@addOnSuccessListener
                }

                PlayGames.getLeaderboardsClient(activity)
                    .submitScoreImmediate(leaderboardId, score)
                    .addOnSuccessListener { data ->
                        val spanRes = data.getScoreResult(spanConstant(timeSpan))
                        result.success(
                            mapOf(
                                "submitted" to true,
                                "configured" to true,
                                "rawScore" to spanRes.rawScore,
                                "formattedScore" to spanRes.formattedScore,
                                "isNewBest" to spanRes.newBest,
                            ),
                        )
                    }
                    .addOnFailureListener { err ->
                        result.success(
                            mapOf(
                                "submitted" to false,
                                "configured" to true,
                                "offline" to !hasNetworkConnection(),
                                "errorCode" to ((err as? ApiException)?.statusCode?.toString()
                                    ?: "submit_failed"),
                                "errorMessage" to (err.localizedMessage ?: "Score submission failed."),
                            ),
                        )
                    }
            }
            .addOnFailureListener { err ->
                result.success(
                    mapOf(
                        "submitted" to false,
                        "configured" to true,
                        "offline" to !hasNetworkConnection(),
                        "errorMessage" to (err.localizedMessage ?: "Auth check failed."),
                    ),
                )
            }
    }

    private fun loadLeaderboard(
        timeSpan: String,
        limit: Int,
        forceReload: Boolean,
        result: MethodChannel.Result,
    ) {
        if (!ensureSdkInitialized()) {
            result.success(
                mapOf(
                    "status" to "not_configured",
                    "configured" to false,
                    "hasNetwork" to hasNetworkConnection(),
                ),
            )
            return
        }
        if (!hasNetworkConnection()) {
            result.success(
                mapOf(
                    "status" to "offline",
                    "configured" to true,
                    "hasNetwork" to false,
                ),
            )
            return
        }

        PlayGames.getGamesSignInClient(activity).isAuthenticated
            .addOnSuccessListener { auth ->
                if (!auth.isAuthenticated) {
                    result.success(
                        mapOf(
                            "status" to "unauthenticated",
                            "configured" to true,
                            "isAuthenticated" to false,
                            "hasNetwork" to true,
                        ),
                    )
                    return@addOnSuccessListener
                }

                PlayGames.getPlayersClient(activity).currentPlayer
                    .addOnSuccessListener { currentPlayer ->
                        val leaderboardId = leaderboardIdForSpan(timeSpan)
                        val span = spanConstant(timeSpan)
                        val leaderboardsClient = PlayGames.getLeaderboardsClient(activity)

                        fetchTopScoresRecursive(
                            client = leaderboardsClient,
                            leaderboardId = leaderboardId,
                            span = span,
                            maxTotal = limit,
                            forceReload = forceReload,
                            collected = mutableListOf(),
                            previousScores = null,
                        ) { topEntries, topError ->
                            if (topError != null && topEntries.isEmpty()) {
                                result.success(
                                    mapOf(
                                        "status" to if (hasNetworkConnection()) "error" else "offline",
                                        "configured" to true,
                                        "isAuthenticated" to true,
                                        "hasNetwork" to hasNetworkConnection(),
                                        "errorMessage" to topError,
                                    ),
                                )
                                return@fetchTopScoresRecursive
                            }

                            leaderboardsClient.loadCurrentPlayerLeaderboardScore(
                                leaderboardId,
                                span,
                                LeaderboardVariant.COLLECTION_PUBLIC,
                            ).addOnSuccessListener { myAnnotated ->
                                val myRaw = myAnnotated.get()?.let { toSnapshot(it, currentPlayer.playerId) }
                                finishLeaderboardPayload(
                                    currentPlayer = currentPlayer,
                                    topEntries = topEntries,
                                    myEntry = myRaw,
                                    result = result,
                                )
                            }.addOnFailureListener {
                                finishLeaderboardPayload(
                                    currentPlayer = currentPlayer,
                                    topEntries = topEntries,
                                    myEntry = null,
                                    result = result,
                                )
                            }
                        }
                    }
                    .addOnFailureListener { err ->
                        result.success(
                            mapOf(
                                "status" to "error",
                                "configured" to true,
                                "isAuthenticated" to true,
                                "errorMessage" to (err.localizedMessage ?: "Failed to load current player."),
                            ),
                        )
                    }
            }
            .addOnFailureListener { err ->
                result.success(
                    mapOf(
                        "status" to if (hasNetworkConnection()) "error" else "offline",
                        "configured" to true,
                        "isAuthenticated" to false,
                        "errorMessage" to (err.localizedMessage ?: "Auth status error."),
                    ),
                )
            }
    }

    private fun fetchTopScoresRecursive(
        client: LeaderboardsClient,
        leaderboardId: String,
        span: Int,
        maxTotal: Int,
        forceReload: Boolean,
        collected: MutableList<RawScoreSnapshot>,
        previousScores: LeaderboardsClient.LeaderboardScores?,
        onDone: (List<RawScoreSnapshot>, String?) -> Unit,
    ) {
        val pageSize = (maxTotal - collected.size).coerceIn(1, 25)
        val task = if (previousScores == null) {
            client.loadTopScores(
                leaderboardId,
                span,
                LeaderboardVariant.COLLECTION_PUBLIC,
                pageSize,
                forceReload,
            )
        } else {
            client.loadMoreScores(
                previousScores.scores,
                pageSize,
                PageDirection.NEXT,
            )
        }

        task.addOnSuccessListener { annotated ->
            val currentScores = annotated.get()
            if (currentScores == null) {
                previousScores?.release()
                onDone(collected, null)
                return@addOnSuccessListener
            }

            val buffer = currentScores.scores
            val count = buffer.count
            for (i in 0 until count) {
                if (collected.size >= maxTotal) break
                collected.add(toSnapshot(buffer[i], fallbackPlayerId = ""))
            }
            previousScores?.release()

            if (count == pageSize && collected.size < maxTotal) {
                fetchTopScoresRecursive(
                    client = client,
                    leaderboardId = leaderboardId,
                    span = span,
                    maxTotal = maxTotal,
                    forceReload = forceReload,
                    collected = collected,
                    previousScores = currentScores,
                    onDone = onDone,
                )
            } else {
                currentScores.release()
                onDone(collected, null)
            }
        }.addOnFailureListener { err ->
            previousScores?.release()
            onDone(collected, err.localizedMessage ?: "Failed to load global scores.")
        }
    }

    private fun toSnapshot(score: LeaderboardScore, fallbackPlayerId: String): RawScoreSnapshot {
        val holder = score.scoreHolder
        val playerId = holder?.playerId ?: fallbackPlayerId
        val name = score.scoreHolderDisplayName.ifBlank {
            holder?.displayName ?: "Player"
        }
        val iconUri = score.scoreHolderIconImageUri
        val avatar = if (iconUri != Uri.EMPTY) {
            iconUri
        } else {
            val hiRes = score.scoreHolderHiResImageUri
            if (hiRes != Uri.EMPTY) hiRes else null
        }
        return RawScoreSnapshot(
            playerId = playerId,
            displayName = name,
            rank = score.rank.toInt(),
            displayRank = score.displayRank,
            score = score.rawScore,
            formattedScore = score.displayScore,
            avatarUri = avatar,
        )
    }

    private fun finishLeaderboardPayload(
        currentPlayer: Player,
        topEntries: List<RawScoreSnapshot>,
        myEntry: RawScoreSnapshot?,
        result: MethodChannel.Result,
    ) {
        val currentAvatarUri = currentPlayer.iconImageUri ?: currentPlayer.hiResImageUri
        val uniqueUris = linkedSetOf<Uri>()
        currentAvatarUri?.let(uniqueUris::add)
        myEntry?.avatarUri?.let(uniqueUris::add)
        for (entry in topEntries) {
            entry.avatarUri?.let(uniqueUris::add)
        }

        resolveAvatarsBatch(uniqueUris.toList()) { resolvedMap ->
            val currentAvatarB64 = currentAvatarUri?.toString()?.let { resolvedMap[it] }
            val topSerialized = topEntries.map { e ->
                mapOf(
                    "playerId" to e.playerId,
                    "displayName" to e.displayName,
                    "rank" to e.rank,
                    "displayRank" to e.displayRank,
                    "score" to e.score.toInt(),
                    "formattedScore" to e.formattedScore,
                    "avatarBase64" to (e.avatarUri?.toString()?.let { resolvedMap[it] }),
                )
            }
            val mySerialized = myEntry?.let { e ->
                mapOf(
                    "playerId" to e.playerId.ifEmpty { currentPlayer.playerId },
                    "displayName" to e.displayName.ifEmpty { currentPlayer.displayName },
                    "rank" to e.rank,
                    "displayRank" to e.displayRank,
                    "score" to e.score.toInt(),
                    "formattedScore" to e.formattedScore,
                    "avatarBase64" to (e.avatarUri?.toString()?.let { resolvedMap[it] } ?: currentAvatarB64),
                )
            }

            result.success(
                mapOf(
                    "status" to "loaded",
                    "configured" to true,
                    "isAuthenticated" to true,
                    "hasNetwork" to true,
                    "currentPlayer" to mapOf(
                        "playerId" to currentPlayer.playerId,
                        "displayName" to currentPlayer.displayName,
                        "avatarBase64" to currentAvatarB64,
                    ),
                    "entries" to topSerialized,
                    "myEntry" to mySerialized,
                ),
            )
        }
    }

    private fun resolveAvatarsBatch(
        uris: List<Uri>,
        onComplete: (Map<String, String>) -> Unit,
    ) {
        val results = ConcurrentHashMap<String, String>()
        val uncached = uris.filter { uri ->
            val key = uri.toString()
            val cached = avatarCache[key]
            if (cached != null) {
                results[key] = cached
                false
            } else {
                true
            }
        }

        if (uncached.isEmpty()) {
            onComplete(results)
            return
        }

        val remaining = AtomicInteger(uncached.size)
        val completed = AtomicBoolean(false)

        fun finishIfDone() {
            if (completed.compareAndSet(false, true)) {
                onComplete(results)
            }
        }

        // Bound wait cleanly so unresponsive ContentProvider URIs never block UI rendering.
        mainHandler.postDelayed({ finishIfDone() }, 1800L)

        for (uri in uncached) {
            resolveAvatarBase64(uri) { b64 ->
                if (!b64.isNullOrEmpty()) {
                    results[uri.toString()] = b64
                }
                if (remaining.decrementAndGet() <= 0) {
                    finishIfDone()
                }
            }
        }
    }

    private fun resolveAvatarBase64(
        uri: Uri?,
        onDone: (String?) -> Unit,
    ) {
        if (uri == null) {
            onDone(null)
            return
        }
        val key = uri.toString()
        avatarCache[key]?.let { cached ->
            onDone(cached)
            return
        }

        mainHandler.post {
            try {
                val done = AtomicBoolean(false)
                lateinit var listener: ImageManager.OnImageLoadedListener
                listener = ImageManager.OnImageLoadedListener { _, drawable, _ ->
                    activeImageListeners.remove(listener)
                    if (!done.compareAndSet(false, true)) return@OnImageLoadedListener
                    val encoded = drawable?.let { encodeDrawablePngBase64(it) }
                    if (encoded != null) {
                        if (avatarCache.size > 150) {
                            avatarCache.clear()
                        }
                        avatarCache[key] = encoded
                    }
                    onDone(encoded)
                }
                activeImageListeners.add(listener)
                ImageManager.create(appContext).loadImage(listener, uri)

                mainHandler.postDelayed({
                    activeImageListeners.remove(listener)
                    if (done.compareAndSet(false, true)) {
                        onDone(null)
                    }
                }, 1400L)
            } catch (_: Exception) {
                onDone(null)
            }
        }
    }

    private fun encodeDrawablePngBase64(drawable: Drawable): String? {
        return try {
            val rawBitmap = if (drawable is BitmapDrawable && drawable.bitmap != null) {
                drawable.bitmap
            } else {
                val w = if (drawable.intrinsicWidth > 0) drawable.intrinsicWidth else 96
                val h = if (drawable.intrinsicHeight > 0) drawable.intrinsicHeight else 96
                Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888).also { bmp ->
                    val canvas = Canvas(bmp)
                    drawable.setBounds(0, 0, canvas.width, canvas.height)
                    drawable.draw(canvas)
                }
            }
            val scaled = if (rawBitmap.width > 96 || rawBitmap.height > 96) {
                Bitmap.createScaledBitmap(rawBitmap, 96, 96, true)
            } else {
                rawBitmap
            }
            val stream = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.PNG, 90, stream)
            if (scaled !== rawBitmap) {
                scaled.recycle()
            }
            Base64.encodeToString(stream.toByteArray(), Base64.NO_WRAP)
        } catch (_: Exception) {
            null
        }
    }

    fun dispose() {
        mainHandler.removeCallbacksAndMessages(null)
        activeImageListeners.clear()
        avatarCache.clear()
    }
}
