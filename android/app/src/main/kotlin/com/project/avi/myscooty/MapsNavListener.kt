package com.project.avi.myscooty

import android.app.Notification
import android.content.ComponentName
import android.content.Context
import android.media.MediaMetadata
import android.media.session.MediaController
import android.media.session.MediaSession
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.EventChannel

/**
 * Reads the phone notifications that drive the scooter cluster: Google Maps
 * directions, the active music session and incoming/ongoing calls. The
 * listener is opt-in: the user must grant notification access in system
 * settings. Nothing is stored here.
 */
class MapsNavListener : NotificationListenerService() {

    companion object {
        private const val MAPS = "com.google.android.apps.maps"
        private const val MAPS_LITE = "com.google.android.apps.mapslite"
        private const val TAG = "MyScootyNav"
        private val mainHandler = Handler(Looper.getMainLooper())

        /** Set by MainActivity while the Flutter event channel is listening. */
        @Volatile
        var sink: EventChannel.EventSink? = null

        @Volatile
        private var lastEvent: Map<String, Any?>? = null

        private fun emit(event: Map<String, Any?>) {
            lastEvent = event
            val target = sink ?: return
            mainHandler.post {
                try {
                    target.success(event)
                } catch (_: Exception) {
                    // The engine may have gone away between the post and here.
                }
            }
        }

        private fun emit(type: String, fields: Map<String, Any?>) {
            val event = fields.toMutableMap()
            event["type"] = type
            event["postedAt"] = System.currentTimeMillis()
            emit(event)
        }

        fun replayLast() {
            val event = lastEvent ?: return
            val target = sink ?: return
            mainHandler.post {
                try {
                    target.success(event)
                } catch (_: Exception) {
                }
            }
        }

        private fun isMaps(packageName: String?) =
            packageName == MAPS || packageName == MAPS_LITE

        private val turnWords = Regex(
            "(turn|head|continue|keep|merge|take|enter|exit|arrive|destination|roundabout|u-turn|ferry|ramp|slight|sharp|toward)",
            RegexOption.IGNORE_CASE
        )
        private val distanceWords = Regex(
            "(\\d+([.,]\\d+)?\\s*(km|m|mi|ft)\\b|\\d+\\s*min)",
            RegexOption.IGNORE_CASE
        )

        private fun looksLikeNavigation(
            title: String,
            text: String,
            subText: String,
            category: String?,
        ): Boolean {
            if (category == Notification.CATEGORY_NAVIGATION) return true
            val combined = "$title $text"
            val turn = turnWords.containsMatchIn(title) ||
                turnWords.containsMatchIn(text)
            val distance = distanceWords.containsMatchIn(text) ||
                distanceWords.containsMatchIn(subText)
            val eta = Regex("\\d+\\s*min", RegexOption.IGNORE_CASE)
                .containsMatchIn(subText)
            return (turn && distance) || (turn && eta)
        }

        private fun text(extras: Bundle?, key: String): String =
            extras?.getCharSequence(key)?.toString()?.trim().orEmpty()

        @Suppress("DEPRECATION")
        private fun mediaToken(extras: Bundle?): MediaSession.Token? {
            if (extras == null) return null
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                extras.getParcelable(
                    Notification.EXTRA_MEDIA_SESSION,
                    MediaSession.Token::class.java
                )
            } else {
                @Suppress("UNCHECKED_CAST")
                extras.getParcelable(Notification.EXTRA_MEDIA_SESSION) as? MediaSession.Token
            }
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        val notification = sbn.notification ?: return
        val extras = notification.extras ?: return
        val title = text(extras, Notification.EXTRA_TITLE)
        val body = text(extras, Notification.EXTRA_TEXT)
        val subText = text(extras, Notification.EXTRA_SUB_TEXT)
        if (title.isEmpty() && body.isEmpty()) return

        when (notification.category) {
            Notification.CATEGORY_CALL -> {
                val name = title.ifEmpty { body }
                if (name.isEmpty()) return
                emit(
                    "call",
                    mapOf(
                        "active" to true,
                        "phase" to if (sbn.isOngoing) "active" else "ringing",
                        "name" to name,
                    )
                )
                return
            }
            Notification.CATEGORY_TRANSPORT -> {
                emitMedia(extras, title, body)
                return
            }
        }

        // Maps notifications carry navigation even when the category is unset.
        if (!isMaps(sbn.packageName)) return
        if (!looksLikeNavigation(title, body, subText, notification.category)) return
        emit(
            "nav",
            mapOf(
                "active" to true,
                "title" to title,
                "text" to body,
                "subText" to subText,
            )
        )
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        val notification = sbn.notification ?: return
        when (notification.category) {
            Notification.CATEGORY_CALL -> {
                emit(
                    "call",
                    mapOf("active" to false, "phase" to "ended", "name" to "")
                )
                return
            }
            Notification.CATEGORY_TRANSPORT -> {
                refreshMediaWithoutNotification()
                return
            }
        }
        if (!isMaps(sbn.packageName)) return
        // A removed Maps notification usually means navigation ended. Flutter
        // keeps the last instruction until the next event, then clears it.
        emit(
            "nav",
            mapOf(
                "active" to false,
                "title" to "",
                "text" to "",
                "subText" to "",
            )
        )
    }

    /** Active sessions still exist when an app posts no transport notification. */
    private fun activeMediaController(): MediaController? {
        return try {
            val manager = getSystemService(Context.MEDIA_SESSION_SERVICE) as? MediaSessionManager
                ?: return null
            val listener = ComponentName(applicationContext, MapsNavListener::class.java)
            manager.getActiveSessions(listener).firstOrNull { it.metadata != null }
        } catch (_: Exception) {
            null
        }
    }

    private fun emitMedia(extras: Bundle, fallbackTitle: String, fallbackArtist: String) {
        val token = mediaToken(extras)
        val controller = token?.let { MediaController(applicationContext, it) }
            ?: activeMediaController()
        if (controller == null && fallbackTitle.isEmpty() && fallbackArtist.isEmpty()) return
        emitMediaController(controller, fallbackTitle, fallbackArtist)
    }

    private fun emitMediaController(
        controller: MediaController?,
        fallbackTitle: String,
        fallbackArtist: String,
    ) {
        if (controller == null && fallbackTitle.isEmpty() && fallbackArtist.isEmpty()) return
        var title = fallbackTitle
        var artist = fallbackArtist
        var playing = false
        var positionMs = 0L
        var durationMs = 0L

        if (controller != null) {
            controller.metadata?.let { metadata ->
                metadata.getString(MediaMetadata.METADATA_KEY_TITLE)
                    ?.trim()?.takeIf { it.isNotEmpty() }?.let { title = it }
                val artistName = metadata.getString(MediaMetadata.METADATA_KEY_ARTIST)
                    ?.trim()?.takeIf { it.isNotEmpty() }
                    ?: metadata.getString(MediaMetadata.METADATA_KEY_ALBUM)
                        ?.trim()?.takeIf { it.isNotEmpty() }
                artistName?.let { artist = it }
                durationMs = metadata.getLong(MediaMetadata.METADATA_KEY_DURATION)
            }
            controller.playbackState?.let { state ->
                playing = state.state == PlaybackState.STATE_PLAYING ||
                    state.state == PlaybackState.STATE_BUFFERING
                positionMs = state.position
            }
        }

        emit(
            "media",
            mapOf(
                "active" to true,
                "title" to title,
                "text" to artist,
                "playing" to playing,
                "positionMs" to positionMs,
                "durationMs" to durationMs,
            )
        )
    }

    private fun refreshMediaWithoutNotification() {
        val hasTransport = activeNotifications?.any {
            it.notification.category == Notification.CATEGORY_TRANSPORT
        } == true
        if (!hasTransport) emitMediaController(activeMediaController(), "", "")
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        // A song or call may already be active when the app opens. Seed the
        // bridge from the current notifications before replaying the last one.
        activeNotifications?.forEach { posted -> onNotificationPosted(posted) }
        replayLast()
        refreshMediaWithoutNotification()
    }
}
