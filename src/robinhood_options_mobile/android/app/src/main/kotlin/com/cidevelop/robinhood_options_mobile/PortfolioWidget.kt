package com.cidevelop.robinhood_options_mobile

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.text.format.DateUtils
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetPlugin

class PortfolioWidget : AppWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_TOGGLE_BALANCE_MASK) {
            val prefs = HomeWidgetPlugin.getData(context)
            val nextHidden = !prefs.getBoolean("portfolio_balances_hidden", false)
            val editor = prefs.edit()
                .putBoolean("portfolio_balances_hidden", nextHidden)
                .putString("portfolio_display_mode", if (nextHidden) "percent_only" else "full")
            if (nextHidden) {
                editor.putLong("portfolio_equity", java.lang.Double.doubleToRawLongBits(0.0))
                editor.putLong("portfolio_change", java.lang.Double.doubleToRawLongBits(0.0))
                editor.putString("portfolio_equity_display", "$••••••")
                editor.putString("portfolio_change_display", "$••••••")
            }
            editor.apply()

            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, PortfolioWidget::class.java))
            onUpdate(context, manager, ids)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val widgetData = HomeWidgetPlugin.getData(context)
        for (appWidgetId in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.widget_portfolio)
            bindPortfolio(context, views, widgetData)

            val intent = Intent(Intent.ACTION_VIEW).apply {
                data = Uri.parse("realizealpha://portfolio")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                appWidgetId,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.content, pendingIntent)

            val toggleIntent = Intent(context, PortfolioWidget::class.java).apply {
                action = ACTION_TOGGLE_BALANCE_MASK
            }
            val togglePendingIntent = PendingIntent.getBroadcast(
                context,
                appWidgetId + 30000,
                toggleIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.toggle_mask_button, togglePendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }

    private fun bindPortfolio(
        context: Context,
        views: RemoteViews,
        widgetData: SharedPreferences
    ) {
        val balancesHidden = widgetData.getBoolean("portfolio_balances_hidden", false)
        val equity = if (balancesHidden) 0.0 else readWidgetDouble(widgetData, "portfolio_equity")
        val change = if (balancesHidden) 0.0 else readWidgetDouble(widgetData, "portfolio_change")
        val changePercent = readWidgetDouble(widgetData, "portfolio_change_percent")
        val marketStatus = widgetData.getString("market_status", "CLOSED") ?: "CLOSED"
        val marketStatusLabel = widgetData.getString("market_status_label", "Closed") ?: "Closed"
        val lastUpdatedMs = readWidgetLong(widgetData, "portfolio_last_updated_ms")

        val equityText = if (balancesHidden) "$••••••" else String.format("$%.2f", equity)
        val changeText = if (balancesHidden) "$••••••" else String.format("$%.2f", change)
        val pctText = String.format("%.2f%%", changePercent * 100.0)

        val trendColorRes = if (changePercent >= 0.0) {
            android.R.color.holo_green_dark
        } else {
            android.R.color.holo_red_dark
        }
        val trendColor = context.getColor(trendColorRes)

        views.setTextViewText(R.id.portfolio_equity, equityText)
        views.setContentDescription(
            R.id.portfolio_equity,
            if (balancesHidden) "Portfolio balance hidden" else "Portfolio value $equityText"
        )
        views.setTextViewText(R.id.portfolio_change, changeText)
        views.setTextColor(R.id.portfolio_change, trendColor)
        views.setTextViewText(R.id.portfolio_change_percent, pctText)
        views.setTextColor(R.id.portfolio_change_percent, trendColor)

        val arrowResId = if (changePercent >= 0.0) R.drawable.ic_arrow_up else R.drawable.ic_arrow_down
        views.setImageViewResource(R.id.change_arrow, arrowResId)

        // Market-hours pill
        val statusColorRes = when (marketStatus) {
            "OPEN" -> android.R.color.holo_green_dark
            "PRE_MKT", "AFTER_HRS" -> android.R.color.holo_orange_dark
            else -> android.R.color.darker_gray
        }
        views.setTextViewText(R.id.market_status_badge, marketStatusLabel)
        views.setTextColor(R.id.market_status_badge, context.getColor(statusColorRes))
        views.setTextViewText(R.id.toggle_mask_button, if (balancesHidden) "Show" else "Hide")
        views.setContentDescription(
            R.id.toggle_mask_button,
            if (balancesHidden) "Show portfolio balance" else "Hide portfolio balance"
        )

        // Relative stale-data timestamp outside regular market hours
        if (marketStatus != "OPEN" && lastUpdatedMs > 0L) {
            val rel = DateUtils.getRelativeTimeSpanString(
                lastUpdatedMs,
                System.currentTimeMillis(),
                DateUtils.MINUTE_IN_MILLIS,
                DateUtils.FORMAT_ABBREV_RELATIVE
            )
            views.setTextViewText(R.id.last_updated_text, "Updated $rel")
            views.setViewVisibility(R.id.last_updated_text, View.VISIBLE)
        } else {
            views.setViewVisibility(R.id.last_updated_text, View.GONE)
        }
    }

    companion object {
        const val ACTION_TOGGLE_BALANCE_MASK =
            "com.cidevelop.robinhood_options_mobile.ACTION_TOGGLE_BALANCE_MASK"

        fun readWidgetDouble(prefs: SharedPreferences, key: String): Double {
            return try {
                java.lang.Double.longBitsToDouble(prefs.getLong(key, java.lang.Double.doubleToRawLongBits(0.0)))
            } catch (_: ClassCastException) {
                try {
                    prefs.getFloat(key, 0.0f).toDouble()
                } catch (_: ClassCastException) {
                    0.0
                }
            }
        }

        fun readWidgetLong(prefs: SharedPreferences, key: String): Long {
            return try {
                prefs.getLong(key, 0L)
            } catch (_: ClassCastException) {
                try {
                    prefs.getInt(key, 0).toLong()
                } catch (_: ClassCastException) {
                    0L
                }
            }
        }
    }
}
