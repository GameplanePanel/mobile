package io.gameplane.gameplane

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/**
 * The Gameplane home-screen widgets. What one shows (a server, or the user's
 * list) is kept per `appWidgetId`, written by the setup screen; the data
 * comes from the snapshots the app writes. A widget only displays (FR-033):
 * its one action is to open the app.
 */
abstract class GameplaneWidgetBase : AppWidgetProvider() {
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

/**
 * The Server widget: one server. Its setup offers only servers. A widget
 * added before My servers became its own widget may still be set to the
 * list; the renderer follows what is stored.
 */
class GameplaneWidgetProvider : GameplaneWidgetBase()

/** The My servers widget: the user's servers. Its setup asks only the panel. */
class GameplaneListWidgetProvider : GameplaneWidgetBase()
