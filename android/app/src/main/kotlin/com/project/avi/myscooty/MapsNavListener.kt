package com.project.avi.myscooty

import android.app.Notification
import android.os.Handler
import android.os.Looper
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import io.flutter.plugin.common.EventChannel

/**
 * Reads the Google Maps navigation notification and forwards a small, stable
 * payload to Flutter. The listener is opt-in: the user must grant notification
 * access in system settings. Nothing is stored.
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
    }

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        if (!isMaps(sbn.packageName)) return
        val notification = sbn.notification ?: return
        val extras = notification.extras ?: return

        val title = extras.getCharSequence(Notification.EXTRA_TITLE)
            ?.toString()?.trim().orEmpty()
        val text = extras.getCharSequence(Notification.EXTRA_TEXT)
            ?.toString()?.trim().orEmpty()
        val subText = extras.getCharSequence(Notification.EXTRA_SUB_TEXT)
            ?.toString()?.trim().orEmpty()
        if (title.isEmpty() && text.isEmpty()) return

        val category = notification.category
        if (!looksLikeNavigation(title, text, subText, category)) return

        emit(
            mapOf(
                "active" to true,
                "title" to title,
                "text" to text,
                "subText" to subText,
                "postedAt" to System.currentTimeMillis(),
            )
        )
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification) {
        if (!isMaps(sbn.packageName)) return
        // A removed Maps notification usually means navigation ended. The
        // notification listener may also be torn down; Flutter keeps the last
        // instruction until the next event, then clears it.
        emit(
            mapOf(
                "active" to false,
                "title" to "",
                "text" to "",
                "subText" to "",
                "postedAt" to System.currentTimeMillis(),
            )
        )
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        replayLast()
    }
}
