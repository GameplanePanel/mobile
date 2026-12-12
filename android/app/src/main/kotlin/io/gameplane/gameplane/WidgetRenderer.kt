package io.gameplane.gameplane

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.res.Configuration
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews

/**
 * Lays out the widget from its configuration and the snapshot of its panel
 * (specs.md, Widgets). Texts come from the snapshot (resolved in the app
 * language by the Dart side); light and dark come from the colour resources
 * (`values-night`). Nothing here talks to the network or runs an action
 * (FR-033).
 */
internal object WidgetRenderer {
    /** Width (dp) from which the server widget uses its medium layout. */
    private const val MEDIUM_WIDTH_DP = 220

    /**
     * Widths (dp) under which the list widget drops a column so the server
     * names keep their room: first the players, then the state text (the
     * coloured dot still shows the state).
     */
    private const val LIST_PLAYERS_WIDTH_DP = 250
    private const val LIST_STATE_WIDTH_DP = 170

    /** Height (dp) of the list widget's header, padding and the rows' height. */
    private const val LIST_FIXED_DP = 56
    private const val LIST_ROW_DP = 28
    private const val MAX_ROWS = 8

    /** Same action as the `home_widget` plugin listens for (a tap on a widget). */
    private const val LAUNCH_ACTION = "es.antonborri.home_widget.action.LAUNCH"

    private val ROWS =
        intArrayOf(
            R.id.row1, R.id.row2, R.id.row3, R.id.row4,
            R.id.row5, R.id.row6, R.id.row7, R.id.row8,
        )
    private val DOTS =
        intArrayOf(
            R.id.dot1, R.id.dot2, R.id.dot3, R.id.dot4,
            R.id.dot5, R.id.dot6, R.id.dot7, R.id.dot8,
        )
    private val NAMES =
        intArrayOf(
            R.id.name1, R.id.name2, R.id.name3, R.id.name4,
            R.id.name5, R.id.name6, R.id.name7, R.id.name8,
        )
    private val PICS =
        intArrayOf(
            R.id.pic1, R.id.pic2, R.id.pic3, R.id.pic4,
            R.id.pic5, R.id.pic6, R.id.pic7, R.id.pic8,
        )
    private val PLAYERS =
        intArrayOf(
            R.id.players1, R.id.players2, R.id.players3, R.id.players4,
            R.id.players5, R.id.players6, R.id.players7, R.id.players8,
        )
    private val STATES =
        intArrayOf(
            R.id.state1, R.id.state2, R.id.state3, R.id.state4,
            R.id.state5, R.id.state6, R.id.state7, R.id.state8,
        )

    fun update(context: Context, manager: AppWidgetManager, appWidgetId: Int) {
        val views =
            try {
                build(context, manager, appWidgetId)
            } catch (e: RuntimeException) {
                // A damaged entry must never leave "Problem loading widget".
                message(context, R.drawable.ic_widget_server, "Gameplane", "", null, null)
            }
        manager.updateAppWidget(appWidgetId, views)
    }

    private fun build(context: Context, manager: AppWidgetManager, appWidgetId: Int): RemoteViews {
        val prefs = widgetPrefs(context)
        val strings = WidgetStrings.load(prefs)
        val config =
            WidgetConfig.load(prefs, appWidgetId)
                ?: return message(
                    context, R.drawable.ic_widget_server,
                    strings["noDataTitle"], strings["noDataBody"], null, null,
                )
        val tap = listLink(config.panelId)
        if (!panelKnown(prefs, config.panelId)) {
            // The panel was removed from the phone: no server data stays.
            return message(
                context, R.drawable.ic_widget_lock,
                strings["signInTitle"], strings["signInBody"], null, null,
            )
        }
        val snapshot =
            Snapshot.load(prefs, config.panelId)
                ?: return message(
                    context, R.drawable.ic_widget_server,
                    strings["noDataTitle"], strings["noDataBody"], tap, null,
                )
        return when (snapshot.status) {
            "sign_in" ->
                message(
                    context, R.drawable.ic_widget_lock,
                    strings["signInTitle"], strings["signInBody"], tap, null,
                )
            "no_access" ->
                message(
                    context, R.drawable.ic_widget_eye,
                    strings["noAccessTitle"], strings["noAccessBody"], tap, null,
                )
            else -> {
                val stale = snapshot.status == "unreachable"
                if (snapshot.fetchedAt == null) {
                    message(
                        context, R.drawable.ic_widget_offline,
                        strings[if (stale) "cannotReach" else "noDataTitle"],
                        strings["noDataBody"], tap, null,
                    )
                } else if (config.isList) {
                    list(context, manager, appWidgetId, snapshot, strings, stale, tap)
                } else {
                    server(context, manager, appWidgetId, config, snapshot, strings, stale, tap)
                }
            }
        }
    }

    // --- Messages: sign in, no access, server is gone, nothing yet ---

    private fun message(
        context: Context,
        icon: Int,
        title: String,
        body: String,
        tap: Uri?,
        description: String?,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_message)
        views.setImageViewResource(R.id.message_icon, icon)
        views.setTextViewText(R.id.message_title, title)
        views.setTextViewText(R.id.message_body, body)
        views.setContentDescription(R.id.root, description ?: "$title. $body")
        views.setOnClickPendingIntent(R.id.root, launch(context, tap))
        return views
    }

    // --- Server widget ---

    private fun server(
        context: Context,
        manager: AppWidgetManager,
        appWidgetId: Int,
        config: WidgetConfig,
        snapshot: Snapshot,
        strings: WidgetStrings,
        stale: Boolean,
        listTap: Uri,
    ): RemoteViews {
        val entry =
            snapshot.servers.firstOrNull {
                it.name == config.name && it.cluster == config.cluster && it.namespace == config.namespace
            }
        if (entry == null) {
            // Missing from the list: no access when the panel withheld its
            // namespace, else deleted or renamed. Never another server.
            return if (snapshot.withheld(config.cluster, config.namespace)) {
                message(
                    context, R.drawable.ic_widget_eye,
                    strings["noAccessTitle"], strings["noAccessBody"], listTap, null,
                )
            } else {
                message(
                    context, R.drawable.ic_widget_server,
                    strings["goneTitle"], strings["goneBody"], listTap, null,
                )
            }
        }
        val widthDp =
            manager.getAppWidgetOptions(appWidgetId).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
        val medium = widthDp >= MEDIUM_WIDTH_DP
        val views =
            RemoteViews(
                context.packageName,
                if (medium) R.layout.widget_server_medium else R.layout.widget_server_small,
            )
        val look = StateLook.of(context, entry.state)
        views.setTextViewText(R.id.tile, entry.initials)
        views.setTextViewText(R.id.name, entry.name)
        views.setTextViewText(R.id.state, entry.stateLabel)
        views.setTextColor(R.id.state, look.text)
        views.setInt(R.id.dot, "setColorFilter", look.dot)
        views.setInt(R.id.chip, "setBackgroundResource", look.chip)
        views.setTextViewText(R.id.players, entry.playersLabel)

        val time = snapshot.fetchedAt
        val warning = context.getColor(R.color.widget_warning_text)
        val muted = context.getColor(R.color.widget_muted)
        if (medium) {
            val subtitle =
                if (entry.game.isEmpty()) snapshot.host else "${entry.game} · ${snapshot.host}"
            views.setTextViewText(R.id.subtitle, subtitle)
            if (stale) {
                views.setTextViewText(
                    R.id.age,
                    "${strings.withTime(context, "dataFrom", time)} · ${strings["cannotReach"]}",
                )
            } else {
                views.setTextViewText(R.id.age, strings.withTime(context, "updated", time))
            }
        } else {
            if (stale) {
                views.setTextViewText(R.id.warning, strings["cannotReach"])
                views.setViewVisibility(R.id.warning, android.view.View.VISIBLE)
                views.setTextViewText(R.id.age, strings.withTime(context, "dataFrom", time))
            } else {
                views.setViewVisibility(R.id.warning, android.view.View.GONE)
                views.setTextViewText(R.id.age, strings.withTime(context, "updated", time))
            }
        }
        views.setImageViewResource(
            R.id.age_icon,
            if (stale) R.drawable.ic_widget_offline else R.drawable.ic_widget_clock,
        )
        views.setTextColor(R.id.age, if (stale) warning else muted)

        val age =
            if (stale) {
                "${strings.withTime(context, "dataFrom", time)}. ${strings["cannotReach"]}"
            } else {
                strings.withTime(context, "updated", time)
            }
        views.setContentDescription(R.id.root, "${entry.description}. $age")
        views.setOnClickPendingIntent(
            R.id.root,
            launch(context, serverLink(config.panelId, entry.cluster, entry.namespace, entry.name)),
        )
        return views
    }

    // --- My servers widget ---

    private fun list(
        context: Context,
        manager: AppWidgetManager,
        appWidgetId: Int,
        snapshot: Snapshot,
        strings: WidgetStrings,
        stale: Boolean,
        tap: Uri,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.widget_list)
        // The launcher reports the height of the widget in portrait as the
        // maximum and in landscape as the minimum.
        val portrait = context.resources.configuration.orientation != Configuration.ORIENTATION_LANDSCAPE
        val heightDp =
            manager.getAppWidgetOptions(appWidgetId).getInt(
                if (portrait) {
                    AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT
                } else {
                    AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT
                },
                110,
            )
        val capacity = ((heightDp - LIST_FIXED_DP) / LIST_ROW_DP).coerceIn(1, MAX_ROWS + 1)
        // The launcher reports the width in portrait as the minimum.
        val widthDp =
            manager.getAppWidgetOptions(appWidgetId).getInt(
                if (portrait) {
                    AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH
                } else {
                    AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH
                },
                LIST_PLAYERS_WIDTH_DP,
            )
        val showPlayers = widthDp >= LIST_PLAYERS_WIDTH_DP
        val showState = widthDp >= LIST_STATE_WIDTH_DP
        val players = if (showPlayers) android.view.View.VISIBLE else android.view.View.GONE
        val state = if (showState) android.view.View.VISIBLE else android.view.View.GONE
        val total = snapshot.servers.size
        val fits = minOf(capacity, MAX_ROWS)
        val shown = if (total <= fits) total else minOf(capacity - 1, MAX_ROWS).coerceAtLeast(1)

        views.setTextViewText(R.id.list_title, strings["listTitle"])
        views.setTextViewText(R.id.list_host, snapshot.host)
        val time = snapshot.fetchedAt
        val ageText =
            if (stale) strings.withTime(context, "fromTime", time) else strings.withTime(context, "updated", time)
        // The header shows the bare time ("18:42"), or "From 16:05" when stale;
        // the full text is spoken.
        views.setTextViewText(R.id.age, if (stale) ageText else clockOnly(context, time))
        views.setImageViewResource(
            R.id.age_icon,
            if (stale) R.drawable.ic_widget_offline else R.drawable.ic_widget_clock,
        )
        views.setTextColor(
            R.id.age,
            context.getColor(if (stale) R.color.widget_warning_text else R.color.widget_muted),
        )

        val spoken = StringBuilder()
        spoken.append(strings["listTitle"]).append(", ").append(snapshot.host).append(". ").append(ageText)
        if (stale) spoken.append(". ").append(strings["cannotReach"])
        for (i in 0 until MAX_ROWS) {
            if (i < shown) {
                val entry = snapshot.servers[i]
                val look = StateLook.of(context, entry.state)
                views.setViewVisibility(ROWS[i], android.view.View.VISIBLE)
                views.setInt(DOTS[i], "setColorFilter", look.dot)
                views.setTextViewText(NAMES[i], entry.name)
                views.setTextViewText(PLAYERS[i], entry.playersShort)
                views.setViewVisibility(PICS[i], players)
                views.setViewVisibility(PLAYERS[i], players)
                views.setTextViewText(STATES[i], entry.stateLabel)
                views.setViewVisibility(STATES[i], state)
                views.setTextColor(STATES[i], look.text)
                spoken.append(". ").append(entry.description)
            } else {
                views.setViewVisibility(ROWS[i], android.view.View.GONE)
            }
        }
        if (total == 0) {
            views.setTextViewText(R.id.empty, strings["empty"])
            views.setViewVisibility(R.id.empty, android.view.View.VISIBLE)
        } else {
            views.setViewVisibility(R.id.empty, android.view.View.GONE)
        }
        if (total > shown) {
            val more = strings["more"].replace("{shown}", "$shown").replace("{total}", "$total")
            views.setTextViewText(R.id.footer, more)
            views.setViewVisibility(R.id.footer, android.view.View.VISIBLE)
            spoken.append(". ").append(more)
        } else {
            views.setViewVisibility(R.id.footer, android.view.View.GONE)
        }
        views.setContentDescription(R.id.root, spoken.toString())
        views.setOnClickPendingIntent(R.id.root, launch(context, tap))
        return views
    }

    private fun clockOnly(context: Context, millis: Long?): String =
        if (millis == null) "" else android.text.format.DateFormat.getTimeFormat(context).format(java.util.Date(millis))

    // --- Taps (FR-032) ---

    private fun listLink(panelId: String): Uri =
        Uri.Builder()
            .scheme("gameplane")
            .authority("widget")
            .appendPath("servers")
            .appendQueryParameter("panel", panelId)
            .build()

    private fun serverLink(panelId: String, cluster: String, namespace: String, name: String): Uri =
        Uri.Builder()
            .scheme("gameplane")
            .authority("widget")
            .appendPath("server")
            .appendQueryParameter("panel", panelId)
            .appendQueryParameter("cluster", cluster)
            .appendQueryParameter("namespace", namespace)
            .appendQueryParameter("name", name)
            .build()

    /**
     * Opens the app (and, with [uri], the server or list the link names; the
     * Dart side reads it through the `home_widget` plugin). The request code is
     * the same for all links: [Intent.filterEquals] tells them apart by data.
     */
    private fun launch(context: Context, uri: Uri?): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
        intent.action = LAUNCH_ACTION
        intent.data = uri
        return PendingIntent.getActivity(
            context,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    /** Colours and chip of one server state. */
    private class StateLook(val dot: Int, val text: Int, val chip: Int) {
        companion object {
            fun of(context: Context, state: String): StateLook =
                when (state) {
                    "running" ->
                        StateLook(
                            context.getColor(R.color.state_running_dot),
                            context.getColor(R.color.state_running_text),
                            R.drawable.chip_running,
                        )
                    "starting", "stopping" ->
                        StateLook(
                            context.getColor(R.color.state_warning_dot),
                            context.getColor(R.color.state_warning_text),
                            R.drawable.chip_warning,
                        )
                    "sleeping" ->
                        StateLook(
                            context.getColor(R.color.state_sleeping_dot),
                            context.getColor(R.color.state_sleeping_text),
                            R.drawable.chip_sleeping,
                        )
                    "failed" ->
                        StateLook(
                            context.getColor(R.color.state_failed_dot),
                            context.getColor(R.color.state_failed_text),
                            R.drawable.chip_failed,
                        )
                    else ->
                        StateLook(
                            context.getColor(R.color.state_stopped_dot),
                            context.getColor(R.color.state_stopped_text),
                            R.drawable.chip_stopped,
                        )
                }
        }
    }
}
