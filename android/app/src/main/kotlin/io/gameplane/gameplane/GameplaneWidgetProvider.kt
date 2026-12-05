package io.gameplane.gameplane

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/**
 * The one Gameplane home-screen widget. What it shows (a server, or the
 * user's list) is chosen when it is added and kept per `appWidgetId`; the
 * data comes from the snapshots the app writes. The widget only displays
 * (FR-033): its one action is to open the app.
 */
class GameplaneWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (id in appWidgetIds) WidgetRenderer.update(context, appWidgetManager, id)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        WidgetRenderer.update(context, appWidgetManager, appWidgetId)
    }

    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        for (id in appWidgetIds) forgetWidget(context, id)
    }
}
