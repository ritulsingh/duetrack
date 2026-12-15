package com.ritul.duetrack

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/** Home-screen widget: safe to spend today, the next EMI, the logging streak and a + to add. */
class DueTrackWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        fun s(key: String, fallback: String) = widgetData.getString(key, null) ?: fallback
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.duetrack_widget).apply {
                setTextViewText(R.id.safe_label, s("safe_label", "Safe to spend today"))
                setTextViewText(R.id.safe_value, s("safe_value", "Open DueTrack"))
                setTextViewText(R.id.safe_sub, s("safe_sub", ""))
                setTextViewText(R.id.emi_title, s("emi_title", "Next EMI"))
                setTextViewText(R.id.emi_sub, s("emi_sub", ""))
                setTextViewText(R.id.streak_value, s("streak_value", "0 days"))
                setTextViewText(R.id.streak_sub, s("streak_sub", "logging streak"))
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("duetrack://home")),
                )
                setOnClickPendingIntent(
                    R.id.widget_add,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("duetrack://quick-add")),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
