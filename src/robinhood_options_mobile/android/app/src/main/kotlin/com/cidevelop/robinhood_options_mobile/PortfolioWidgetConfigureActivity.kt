package com.cidevelop.robinhood_options_mobile

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.widget.Button
import android.widget.RadioGroup
import es.antonborri.home_widget.HomeWidgetPlugin

class PortfolioWidgetConfigureActivity : Activity() {
    private var appWidgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)
        setContentView(R.layout.activity_widget_configure)

        appWidgetId = intent?.extras?.getInt(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

        if (appWidgetId == AppWidgetManager.INVALID_APPWIDGET_ID) {
            finish()
            return
        }

        val privacyGroup = findViewById<RadioGroup>(R.id.config_privacy_group)
        val accountGroup = findViewById<RadioGroup>(R.id.config_account_group)
        val saveButton = findViewById<Button>(R.id.config_save_button)

        saveButton.setOnClickListener {
            val privacyMode = if (privacyGroup.checkedRadioButtonId == R.id.config_privacy_masked) {
                "percentOnly"
            } else {
                "auto"
            }
            val accountScope = if (accountGroup.checkedRadioButtonId == R.id.config_account_paper) {
                "paper"
            } else {
                "active"
            }

            val prefs = HomeWidgetPlugin.getData(this)
            val editor = prefs.edit()
                .putString("widget_privacy_mode_override", privacyMode)
                .putString("widget_account_scope", accountScope)
            if (privacyMode == "percentOnly") {
                editor.putBoolean("portfolio_balances_hidden", true)
                editor.putString("portfolio_display_mode", "percent_only")
                editor.putLong("portfolio_equity", java.lang.Double.doubleToRawLongBits(0.0))
                editor.putLong("portfolio_change", java.lang.Double.doubleToRawLongBits(0.0))
                editor.putString("portfolio_equity_display", "$••••••")
                editor.putString("portfolio_change_display", "$••••••")
            }
            editor.apply()

            val manager = AppWidgetManager.getInstance(this)
            PortfolioWidget().onUpdate(this, manager, intArrayOf(appWidgetId))

            val resultValue = Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            setResult(RESULT_OK, resultValue)
            finish()
        }
    }
}
