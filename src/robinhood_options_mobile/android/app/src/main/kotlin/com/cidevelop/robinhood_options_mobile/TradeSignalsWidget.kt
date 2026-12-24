package com.cidevelop.robinhood_options_mobile

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin
import org.json.JSONArray

class TradeSignalsWidget : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val widgetData = HomeWidgetPlugin.getData(context)
        val rawJson = widgetData.getString("trade_signals_data", "[]") ?: "[]"

        val rowIds = intArrayOf(R.id.widget_row_1, R.id.widget_row_2, R.id.widget_row_3, R.id.widget_row_4)
        val labelIds = intArrayOf(
            R.id.widget_row_1_label,
            R.id.widget_row_2_label,
            R.id.widget_row_3_label,
            R.id.widget_row_4_label
        )
        val valueIds = intArrayOf(
            R.id.widget_row_1_value,
            R.id.widget_row_2_value,
            R.id.widget_row_3_value,
            R.id.widget_row_4_value
        )

        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_list)
            views.setTextViewText(R.id.widget_list_title, "Trade Signals")
            val marketStatus = widgetData.getString("market_status", "CLOSED") ?: "CLOSED"
            val marketStatusLabel = widgetData.getString("market_status_label", "Closed") ?: "Closed"
            val statusColorRes = when (marketStatus) {
                "OPEN" -> android.R.color.holo_green_dark
                "PRE_MKT", "AFTER_HRS" -> android.R.color.holo_orange_dark
                else -> android.R.color.darker_gray
            }
            views.setTextViewText(R.id.widget_list_status, marketStatusLabel)
            views.setTextColor(R.id.widget_list_status, context.getColor(statusColorRes))
            for (i in rowIds.indices) {
                views.setViewVisibility(rowIds[i], View.GONE)
            }

            try {
                val arr = JSONArray(rawJson)
                if (arr.length() == 0) {
                    views.setTextViewText(R.id.widget_list_empty, "No active signals")
                    views.setViewVisibility(R.id.widget_list_empty, View.VISIBLE)
                } else {
                    views.setViewVisibility(R.id.widget_list_empty, View.GONE)
                    val count = minOf(arr.length(), rowIds.size)
                    for (i in 0 until count) {
                        val item = arr.getJSONObject(i)
                        val symbol = item.optString("symbol", "N/A")
                        val signalType = item.optString("signalType", "HOLD").uppercase()
                        val strength = item.optInt("strength", 0)
                        val colorRes = when (signalType) {
                            "BUY" -> android.R.color.holo_green_dark
                            "SELL" -> android.R.color.holo_red_dark
                            else -> android.R.color.holo_orange_dark
                        }
                        views.setTextViewText(labelIds[i], "$symbol $signalType")
                        views.setTextViewText(valueIds[i], "${strength}%")
                        views.setTextColor(valueIds[i], context.getColor(colorRes))
                        views.setViewVisibility(rowIds[i], View.VISIBLE)
                    }
                }
            } catch (_: Exception) {
                views.setTextViewText(R.id.widget_list_empty, "Signals unavailable")
                views.setViewVisibility(R.id.widget_list_empty, View.VISIBLE)
            }

            val intent = Intent(Intent.ACTION_VIEW).apply {
                data = Uri.parse("realizealpha://signals")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                appWidgetId + 20000,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_list_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
