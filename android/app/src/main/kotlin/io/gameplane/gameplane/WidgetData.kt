package io.gameplane.gameplane

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject

// What the Dart side of the app writes for the home-screen widgets and what
// the setup screen stores for one widget. The widgets only read it and lay it
// out (FR-033); see specs.md, Widgets, for the contract.

/** Preferences file of the `home_widget` plugin, which the Dart code writes to. */
private const val PREFERENCES = "HomeWidgetPreferences"
private const val KEY_PANELS = "gameplane_widget_panels"
private const val KEY_STRINGS = "gameplane_widget_strings"
private const val KEY_SNAPSHOT = "gameplane_widget_snapshot_"
private const val KEY_CONFIG = "gameplane_widget_config_"

internal fun widgetPrefs(context: Context): SharedPreferences =
    context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

/** Forgets what widget [appWidgetId] showed (the widget was removed). */
internal fun forgetWidget(context: Context, appWidgetId: Int) {
    widgetPrefs(context).edit().remove(KEY_CONFIG + appWidgetId).apply()
}

private fun JSONObject.str(key: String): String =
    if (isNull(key)) "" else optString(key, "")

private fun parseObject(text: String?): JSONObject? =
    try {
        if (text.isNullOrEmpty()) null else JSONObject(text)
    } catch (e: org.json.JSONException) {
        null
    }

/** What one widget shows: the user's list, or one server of a panel. */
internal class WidgetConfig(
    val panelId: String,
    val isList: Boolean,
    val cluster: String,
    val namespace: String,
    val name: String,
) {
    companion object {
        fun load(prefs: SharedPreferences, appWidgetId: Int): WidgetConfig? {
            val json = parseObject(prefs.getString(KEY_CONFIG + appWidgetId, null)) ?: return null
            val panelId = json.str("panelId")
            if (panelId.isEmpty()) return null
            return WidgetConfig(
                panelId = panelId,
                isList = json.str("kind") != "server",
                cluster = json.str("cluster"),
                namespace = json.str("namespace"),
                name = json.str("name"),
            )
        }
    }
}

/** One server of a snapshot, with the texts already in the app language. */
internal class ServerEntry(
    val cluster: String,
    val namespace: String,
    val name: String,
    val game: String,
    val initials: String,
    val state: String,
    val stateLabel: String,
    val playersLabel: String,
    val playersShort: String,
    val description: String,
)

/** The data of one panel: `ok`, `sign_in`, `no_access` or `unreachable`. */
internal class Snapshot(
    val host: String,
    val status: String,
    val fetchedAt: Long?,
    val servers: List<ServerEntry>,
    private val noAccess: List<Pair<String, String>>,
) {
    /** The user lost the rights to see [cluster]/[namespace] (not deleted). */
    fun withheld(cluster: String, namespace: String): Boolean =
        noAccess.any { it.first == cluster && (it.second.isEmpty() || it.second == namespace) }

    companion object {
        fun load(prefs: SharedPreferences, panelId: String): Snapshot? {
            val json = parseObject(prefs.getString(KEY_SNAPSHOT + panelId, null)) ?: return null
            val servers = ArrayList<ServerEntry>()
            val list = json.optJSONArray("servers") ?: JSONArray()
            for (i in 0 until list.length()) {
                val s = list.optJSONObject(i) ?: continue
                servers.add(
                    ServerEntry(
                        cluster = s.str("cluster"),
                        namespace = s.str("namespace"),
                        name = s.str("name"),
                        game = s.str("game"),
                        initials = s.str("initials"),
                        state = s.str("state"),
                        stateLabel = s.str("stateLabel"),
                        playersLabel = s.str("playersLabel"),
                        playersShort = s.str("playersShort"),
                        description = s.str("description"),
                    ),
                )
            }
            val gaps = ArrayList<Pair<String, String>>()
            val gapList = json.optJSONArray("noAccess") ?: JSONArray()
            for (i in 0 until gapList.length()) {
                val g = gapList.optJSONObject(i) ?: continue
                gaps.add(Pair(g.str("cluster"), g.str("namespace")))
            }
            return Snapshot(
                host = json.str("host"),
                status = json.str("status"),
                fetchedAt = if (json.isNull("fetchedAt")) null else json.optLong("fetchedAt"),
                servers = servers,
                noAccess = gaps,
            )
        }
    }
}

/** Whether the app lists [panelId] among its panels (false when it was removed). */
internal fun panelKnown(prefs: SharedPreferences, panelId: String): Boolean {
    val text = prefs.getString(KEY_PANELS, null) ?: return true
    return try {
        val list = JSONArray(text)
        (0 until list.length()).any { list.optJSONObject(it)?.optString("id") == panelId }
    } catch (e: org.json.JSONException) {
        true
    }
}

/**
 * The texts of the widgets in the app language. Until the app has written
 * them (a widget added before its first start) English defaults are used.
 */
internal class WidgetStrings(private val map: Map<String, String>) {
    operator fun get(key: String): String = map[key] ?: DEFAULTS[key] ?: ""

    /** [template] (a `{time}` text) with [millis] as the phone's clock time. */
    fun withTime(context: Context, key: String, millis: Long?): String {
        val time =
            if (millis == null) ""
            else android.text.format.DateFormat.getTimeFormat(context).format(java.util.Date(millis))
        return this[key].replace("{time}", time)
    }

    companion object {
        private val DEFAULTS =
            mapOf(
                "updated" to "Updated {time}",
                "dataFrom" to "Data from {time}",
                "fromTime" to "From {time}",
                "cannotReach" to "Cannot reach the panel",
                "signInTitle" to "Sign in",
                "signInBody" to "Open Gameplane to sign in",
                "noAccessTitle" to "No access",
                "noAccessBody" to "You can no longer see this server",
                "goneTitle" to "Server is gone",
                "goneBody" to "Tap to pick another",
                "noDataTitle" to "Nothing to show yet",
                "noDataBody" to "Open Gameplane to load your servers",
                "listTitle" to "My servers",
                "empty" to "No servers yet",
                "more" to "{shown} of {total} servers",
            )

        fun load(prefs: SharedPreferences): WidgetStrings {
            val json = parseObject(prefs.getString(KEY_STRINGS, null))
            val map = HashMap<String, String>()
            if (json != null) {
                for (key in json.keys()) map[key] = json.str(key)
            }
            return WidgetStrings(map)
        }
    }
}
