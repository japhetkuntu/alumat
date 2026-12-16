package com.alumunion.alumunion_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** The home screen widget. It draws what the app last saved: see lib/core/home_widget. */
class MemberWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        manager.updateAppWidget(ids, draw(context))
    }

    companion object {
        private const val STORE = "home_widget"
        private const val KEY = "content"

        fun show(context: Context, json: String?) {
            context.getSharedPreferences(STORE, Context.MODE_PRIVATE).edit().apply {
                if (json == null) remove(KEY) else putString(KEY, json)
            }.apply()
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, MemberWidget::class.java))
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, draw(context))
        }

        private fun draw(context: Context): RemoteViews {
            val saved = context.getSharedPreferences(STORE, Context.MODE_PRIVATE).getString(KEY, null)
            val card = saved?.let { runCatching { JSONObject(it) }.getOrNull() }
            val views = RemoteViews(context.packageName, R.layout.member_widget)

            val background = runCatching { Color.parseColor(card?.optString("color")) }
                .getOrDefault(Color.rgb(0x25, 0x63, 0xEB))
            val light = (0.299 * Color.red(background) + 0.587 * Color.green(background) +
                0.114 * Color.blue(background)) / 255 > 0.65
            val ink = if (light) Color.rgb(0x1A, 0x1A, 0x1A) else Color.WHITE
            views.setInt(R.id.widget_background, "setColorFilter", background)

            fun line(id: Int, text: String?) {
                views.setViewVisibility(id, if (text.isNullOrBlank()) View.GONE else View.VISIBLE)
                views.setTextViewText(id, text ?: "")
                views.setTextColor(id, ink)
            }
            fun field(key: String) = card?.takeIf { it.has(key) }?.getString(key)

            if (card == null) {
                line(R.id.widget_community, null)
                line(R.id.widget_name, "AlumUnion")
                line(R.id.widget_number, "Open the app to sign in")
                line(R.id.widget_status, null)
                line(R.id.widget_event, null)
            } else {
                line(R.id.widget_community, field("community"))
                line(R.id.widget_name, field("name"))
                line(R.id.widget_number, field("number"))
                line(R.id.widget_status, field("status"))
                val event = card.optJSONObject("event")
                    ?.takeIf { it.getLong("at") > System.currentTimeMillis() }
                line(R.id.widget_event, event?.let {
                    val day = SimpleDateFormat("EEE d MMM", Locale.getDefault()).format(Date(it.getLong("at")))
                    "Next: ${it.getString("title")} · $day"
                })
            }

            context.packageManager.getLaunchIntentForPackage(context.packageName)?.let {
                it.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                views.setOnClickPendingIntent(
                    R.id.widget_root,
                    PendingIntent.getActivity(
                        context, 0, it,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    ),
                )
            }
            return views
        }
    }
}
