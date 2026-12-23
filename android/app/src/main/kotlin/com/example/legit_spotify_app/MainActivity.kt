package com.example.legit_spotify_app

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Debug
import android.provider.Settings
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.BufferedReader
import java.io.File
import java.io.FileReader
import java.net.InetSocketAddress
import java.net.Socket
import java.security.MessageDigest

class MainActivity : AudioServiceActivity() {
    private val CHANNEL = "com.spotify.legit/audio_route"

    // Genuine Developer Signing Certificate SHA-256 Fingerprint
    // Blocks repacked / tampered APKs, Lucky Patcher, MT Manager modifications
    private val GENUINE_SIGNATURE_SHA256 = "D3:8F:2C:F4:36:AE:3E:C4:FB:2E:62:E0:83:C0:82:D4:68:E5:4C:53:90:08:67:69:82:7D:B2:A8:75:3C:AC:DB"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getAudioDeviceInfo" -> {
                    try {
                        val audioManager = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                        val cm = getSystemService(Context.CONNECTIVITY_SERVICE) as ConnectivityManager

                        var deviceName = "This Phone"
                        var deviceType = "speaker"
                        var isBluetooth = false
                        var bluetoothName = ""

                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val devices = audioManager.getDevices(AudioManager.GET_DEVICES_OUTPUTS)
                            for (dev in devices) {
                                val type = dev.type
                                val isBtType = type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                                        type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                                        (Build.VERSION.SDK_INT >= 31 && (type == AudioDeviceInfo.TYPE_BLE_HEADSET || type == AudioDeviceInfo.TYPE_BLE_SPEAKER))

                                if (isBtType) {
                                    isBluetooth = true
                                    deviceType = "bluetooth"
                                    val pName = dev.productName?.toString()?.trim()
                                    deviceName = if (!pName.isNullOrEmpty()) pName else "Bluetooth Earbuds"
                                    bluetoothName = deviceName
                                    break
                                } else if (type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                                    type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                                    type == AudioDeviceInfo.TYPE_USB_HEADSET
                                ) {
                                    deviceType = "wired"
                                    deviceName = "Wired Headphones"
                                }
                            }
                        } else {
                            if (audioManager.isBluetoothA2dpOn || audioManager.isBluetoothScoOn) {
                                isBluetooth = true
                                deviceType = "bluetooth"
                                deviceName = "Bluetooth Audio"
                                bluetoothName = "Bluetooth Audio"
                            } else if (audioManager.isWiredHeadsetOn) {
                                deviceType = "wired"
                                deviceName = "Wired Headphones"
                            }
                        }

                        var isWifi = false
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            val net = cm.activeNetwork
                            val caps = cm.getNetworkCapabilities(net)
                            isWifi = caps != null && caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI)
                        } else {
                            val info = cm.activeNetworkInfo
                            isWifi = info != null && info.isConnected && info.type == ConnectivityManager.TYPE_WIFI
                        }

                        val data = hashMapOf<String, Any>(
                            "deviceName" to deviceName,
                            "deviceType" to deviceType,
                            "isBluetooth" to isBluetooth,
                            "bluetoothName" to bluetoothName,
                            "isWifiConnected" to isWifi
                        )
                        result.success(data)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }
                "openBluetoothSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_BLUETOOTH_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", e.localizedMessage, null)
                    }
                }
                "openCastSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_CAST_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        try {
                            val intent = Intent(Settings.ACTION_WIRELESS_SETTINGS)
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            startActivity(intent)
                            result.success(true)
                        } catch (e2: Exception) {
                            result.error("ERROR", e2.localizedMessage, null)
                        }
                    }
                }
                "getDeviceArch" -> {
                    try {
                        val is64Bit = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                            android.os.Process.is64Bit()
                        } else {
                            Build.SUPPORTED_64_BIT_ABIS.isNotEmpty()
                        }
                        result.success(if (is64Bit) "arm64" else "armv7")
                    } catch (e: Exception) {
                        result.success("arm64")
                    }
                }
                "installApk" -> {
                    try {
                        val filePath = call.argument<String>("filePath")
                        if (filePath.isNullOrEmpty()) {
                            result.error("INVALID_PATH", "filePath is null or empty", null)
                        } else {
                            val file = java.io.File(filePath).canonicalFile
                            val cacheCanon = applicationContext.cacheDir.canonicalPath
                            val filesCanon = applicationContext.filesDir.canonicalPath
                            val insideAppStorage = file.path.startsWith(cacheCanon) || file.path.startsWith(filesCanon)
                            if (!insideAppStorage || !file.exists()) {
                                result.error("FILE_NOT_FOUND", "APK file is invalid or missing", null)
                            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                                !packageManager.canRequestPackageInstalls()
                            ) {
                                try {
                                    val permissionIntent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                                        data = android.net.Uri.parse("package:${applicationContext.packageName}")
                                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                    }
                                    startActivity(permissionIntent)
                                } catch (_: Exception) {}
                                result.success(false)
                            } else {
                                val intent = Intent(Intent.ACTION_VIEW)
                                val uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                                    androidx.core.content.FileProvider.getUriForFile(
                                        applicationContext,
                                        "${applicationContext.packageName}.fileprovider",
                                        file
                                    )
                                } else {
                                    android.net.Uri.fromFile(file)
                                }
                                intent.setDataAndType(uri, "application/vnd.android.package-archive")
                                intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                intent.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP)

                                try {
                                    val resolveInfos = packageManager.queryIntentActivities(intent, PackageManager.MATCH_DEFAULT_ONLY)
                                    for (resolveInfo in resolveInfos) {
                                        grantUriPermission(resolveInfo.activityInfo.packageName, uri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                    }
                                } catch (_: Exception) {}

                                startActivity(intent)
                                result.success(true)
                            }
                        }
                    } catch (e: Exception) {
                        result.error("INSTALL_ERROR", e.localizedMessage, null)
                    }
                }
                "checkSecurityStatus" -> {
                    Thread {
                        try {
                            val violations = mutableListOf<String>()

                            val isRooted = checkRootStatus()
                            if (isRooted) violations.add("DEVICE_ROOTED")

                            val isEmulator = checkEmulatorStatus()
                            if (isEmulator) violations.add("EMULATOR_DETECTED")

                            val isDebugger = checkDebuggerStatus()
                            if (isDebugger) violations.add("DEBUGGER_ATTACHED")

                            val currentSignature = getSigningCertificateSha256()
                            val isTampered = currentSignature.isEmpty() ||
                                    !currentSignature.equals(GENUINE_SIGNATURE_SHA256, ignoreCase = true)
                            if (isTampered) violations.add("APK_SIGNATURE_TAMPERED")

                            val isHooked = checkFridaOrHookPresent()
                            if (isHooked) violations.add("HOOKING_FRAMEWORK_DETECTED")

                            val data = hashMapOf<String, Any>(
                                "isSecure" to violations.isEmpty(),
                                "isRooted" to isRooted,
                                "isEmulator" to isEmulator,
                                "isDebugger" to isDebugger,
                                "isTampered" to isTampered,
                                "isHooked" to isHooked,
                                "signatureSha256" to currentSignature,
                                "violations" to violations
                            )
                            runOnUiThread { result.success(data) }
                        } catch (e: Exception) {
                            runOnUiThread { result.error("SECURITY_CHECK_ERROR", e.localizedMessage, null) }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }
    }

    // =========================================================================
    // PRODUCTION SECURITY & ANTI-TAMPER DEFENSE SUITE
    // =========================================================================

    private fun checkRootStatus(): Boolean {
        // 1. Build Tags check
        val buildTags = Build.TAGS
        if (buildTags != null && buildTags.contains("test-keys")) {
            return true
        }

        // 2. Binary existence check
        val suPaths = arrayOf(
            "/system/app/Superuser.apk",
            "/sbin/su",
            "/system/bin/su",
            "/system/xbin/su",
            "/data/local/xbin/su",
            "/data/local/bin/su",
            "/system/sd/xbin/su",
            "/system/bin/failsafe/su",
            "/data/local/su",
            "/su/bin/su",
            "/data/adb/magisk"
        )
        for (path in suPaths) {
            if (File(path).exists()) return true
        }

        // 3. Execution check
        return try {
            val process = Runtime.getRuntime().exec(arrayOf("which", "su"))
            val exited = process.waitFor()
            process.destroy()
            exited == 0
        } catch (_: Exception) {
            false
        }
    }

    private fun checkEmulatorStatus(): Boolean {
        return (Build.FINGERPRINT.startsWith("generic") ||
                Build.FINGERPRINT.startsWith("unknown") ||
                Build.MODEL.contains("google_sdk") ||
                Build.MODEL.contains("Emulator") ||
                Build.MODEL.contains("Android SDK built for x86") ||
                Build.MANUFACTURER.contains("Genymotion") ||
                Build.HARDWARE.contains("goldfish") ||
                Build.HARDWARE.contains("ranchu") ||
                Build.PRODUCT.contains("sdk_google") ||
                Build.PRODUCT.contains("google_sdk") ||
                Build.PRODUCT.contains("sdk") ||
                Build.PRODUCT.contains("sdk_x86") ||
                Build.PRODUCT.contains("vbox86p") ||
                Build.BOARD.lowercase().contains("nox") ||
                Build.BOOTLOADER.lowercase().contains("nox"))
    }

    private fun checkDebuggerStatus(): Boolean {
        if (Debug.isDebuggerConnected() || Debug.waitingForDebugger()) return true
        val isDebuggable = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
        // When running in production release build, debuggable flag must be false
        if (isDebuggable && !BuildConfig.DEBUG) return true

        // Check TracerPid in /proc/self/status
        return try {
            var tracerPid = 0
            BufferedReader(FileReader("/proc/self/status")).use { reader ->
                var line: String?
                while (reader.readLine().also { line = it } != null) {
                    if (line!!.startsWith("TracerPid:")) {
                        tracerPid = line!!.substring("TracerPid:".length).trim().toIntOrNull() ?: 0
                        break
                    }
                }
            }
            tracerPid > 0
        } catch (_: Exception) {
            false
        }
    }

    private fun getSigningCertificateSha256(): String {
        return try {
            val pm = packageManager
            val certBytes = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val packageInfo = pm.getPackageInfo(packageName, PackageManager.GET_SIGNING_CERTIFICATES)
                packageInfo.signingInfo?.apkContentsSigners?.firstOrNull()?.toByteArray()
            } else {
                @Suppress("DEPRECATION")
                val packageInfo = pm.getPackageInfo(packageName, PackageManager.GET_SIGNATURES)
                @Suppress("DEPRECATION")
                packageInfo.signatures?.firstOrNull()?.toByteArray()
            }
            if (certBytes != null) {
                val md = MessageDigest.getInstance("SHA-256")
                val digest = md.digest(certBytes)
                digest.joinToString(":") { "%02X".format(it) }
            } else ""
        } catch (_: Exception) {
            ""
        }
    }

    private fun checkFridaOrHookPresent(): Boolean {
        // 1. Check for Frida / Xposed shared libraries in /proc/self/maps
        try {
            BufferedReader(FileReader("/proc/self/maps")).use { reader ->
                var line: String?
                while (reader.readLine().also { line = it } != null) {
                    val lower = line!!.lowercase()
                    if (lower.contains("frida") || lower.contains("gadget") || lower.contains("xposed")) {
                        return true
                    }
                }
            }
        } catch (_: Exception) {}

        // 2. Check Frida default server port (27042)
        try {
            Socket().use { socket ->
                socket.connect(InetSocketAddress("127.0.0.1", 27042), 50)
                return true
            }
        } catch (_: Exception) {}

        return false
    }
}
