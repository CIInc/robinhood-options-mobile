package com.cidevelop.robinhood_options_mobile

import android.app.ActivityManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyInfo
import android.security.keystore.KeyProperties
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.renderer.FlutterUiDisplayListener
import io.flutter.plugin.common.MethodChannel
import java.security.KeyStore
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.SecretKeyFactory

class MainActivity: FlutterFragmentActivity() {
    companion object {
        private const val BACKGROUND_CHANNEL = "com.realizealpha.background_execution"
        private const val SECURE_STORAGE_CHANNEL = "com.realizealpha.secure_storage"
        private const val HW_PROBE_ALIAS = "realizealpha_hw_security_probe"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.renderer.addIsDisplayingFlutterUiListener(object : FlutterUiDisplayListener {
            override fun onFlutterUiDisplayed() {
                // Once Flutter UI renders its first frame, clear the window background
                // so it does not remain in memory or flash behind any transparent routes.
                window.setBackgroundDrawable(null)
            }

            override fun onFlutterUiNoLongerDisplayed() {}
        })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, BACKGROUND_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPlatformReadiness" -> result.success(inspectBackgroundReadiness())
                    "openBatteryOptimizationSettings", "openBackgroundSettings" -> {
                        result.success(openBatteryOptimizationSettings())
                    }
                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SECURE_STORAGE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "inspectHardwareSecurity" -> result.success(inspectHardwareSecurity())
                    else -> result.notImplemented()
                }
            }
    }

    private fun inspectBackgroundReadiness(): Map<String, Any> {
        val powerManager = getSystemService(Context.POWER_SERVICE) as? PowerManager
        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager

        val ignoringBatteryOptimizations =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && powerManager != null) {
                powerManager.isIgnoringBatteryOptimizations(packageName)
            } else {
                true
            }
        val powerSaveMode =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP && powerManager != null) {
                powerManager.isPowerSaveMode
            } else {
                false
            }
        val backgroundRestricted =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P && activityManager != null) {
                activityManager.isBackgroundRestricted
            } else {
                false
            }

        return mapOf(
            "platform" to "android",
            "ignoringBatteryOptimizations" to ignoringBatteryOptimizations,
            "powerSaveMode" to powerSaveMode,
            "backgroundRestricted" to backgroundRestricted,
            "manufacturer" to (Build.MANUFACTURER ?: ""),
            "model" to (Build.MODEL ?: ""),
            "canOpenSettings" to true
        )
    }

    private fun openBatteryOptimizationSettings(): Boolean {
        val packageUri = Uri.fromParts("package", packageName, null)
        val candidates = buildList {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                add(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
            }
            add(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri))
        }
        for (intent in candidates) {
            try {
                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                startActivity(intent)
                return true
            } catch (_: Exception) {
                // Fall through to application details settings.
            }
        }
        return false
    }

    private fun inspectHardwareSecurity(): Map<String, Any> {
        val strongBoxSupported =
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.P &&
                packageManager.hasSystemFeature(PackageManager.FEATURE_STRONGBOX_KEYSTORE)
        var hardwareBacked = false
        var strongBoxBacked = false
        var securityLevel = "software"

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            try {
                val keyStore = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
                if (!keyStore.containsAlias(HW_PROBE_ALIAS)) {
                    val builder = KeyGenParameterSpec.Builder(
                        HW_PROBE_ALIAS,
                        KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
                    )
                        .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                        .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                        .setKeySize(256)
                    if (strongBoxSupported && Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                        builder.setIsStrongBoxBacked(true)
                    }
                    val keyGenerator = KeyGenerator.getInstance(
                        KeyProperties.KEY_ALGORITHM_AES,
                        "AndroidKeyStore"
                    )
                    keyGenerator.init(builder.build())
                    keyGenerator.generateKey()
                }

                val secretKey = keyStore.getKey(HW_PROBE_ALIAS, null) as? SecretKey
                if (secretKey != null) {
                    val factory = SecretKeyFactory.getInstance(
                        secretKey.algorithm,
                        "AndroidKeyStore"
                    )
                    val keyInfo = factory.getKeySpec(secretKey, KeyInfo::class.java) as KeyInfo
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        val level = keyInfo.securityLevel
                        strongBoxBacked = level == KeyProperties.SECURITY_LEVEL_STRONGBOX
                        hardwareBacked = strongBoxBacked ||
                            level == KeyProperties.SECURITY_LEVEL_TRUSTED_ENVIRONMENT
                        securityLevel = when {
                            strongBoxBacked -> "strongbox"
                            hardwareBacked -> "tee"
                            else -> "software"
                        }
                    } else {
                        @Suppress("DEPRECATION")
                        hardwareBacked = keyInfo.isInsideSecureHardware
                        strongBoxBacked = hardwareBacked && strongBoxSupported
                        securityLevel = when {
                            strongBoxBacked -> "strongbox"
                            hardwareBacked -> "tee"
                            else -> "software"
                        }
                    }
                }
            } catch (_: Exception) {
                hardwareBacked = false
                strongBoxBacked = false
                securityLevel = "software"
            }
        }

        return mapOf(
            "platform" to "android",
            "storageBackend" to "Android Keystore",
            "hardwareBacked" to hardwareBacked,
            "strongBoxBacked" to strongBoxBacked,
            "securityLevel" to securityLevel
        )
    }
}
