package vn.family.karaoke_tv

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.webkit.WebView
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {

    private val blockWebViewFocus = ViewTreeObserver.OnGlobalLayoutListener {
        disableWebViewFocus(window.decorView)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.decorView.viewTreeObserver.addOnGlobalLayoutListener(blockWebViewFocus)
    }

    override fun onDestroy() {
        window.decorView.viewTreeObserver.removeOnGlobalLayoutListener(blockWebViewFocus)
        super.onDestroy()
    }

    /**
     * In-app update (lib/services/app_updater.dart):
     *  canInstall           -> whether this app may install packages
     *  openInstallSettings  -> the "install unknown apps" switch for this app
     *  install(path)        -> hand the downloaded APK to the system installer
     */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "karaoke_tv/updater")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstall" -> result.success(canInstall())
                    "openInstallSettings" -> result.success(openInstallSettings())
                    "install" -> {
                        val path = call.argument<String>("path")
                        if (path == null) {
                            result.error("args", "path missing", null)
                        } else {
                            try {
                                install(File(path))
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("install", e.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun canInstall(): Boolean =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.O || packageManager.canRequestPackageInstalls()

    /** Returns false when the device has no such settings screen (some TV boxes). */
    private fun openInstallSettings(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return false
        return try {
            startActivity(
                Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            true
        } catch (e: ActivityNotFoundException) {
            false
        }
    }

    private fun install(apk: File) {
        val uri = FileProvider.getUriForFile(this, "$packageName.updates", apk)
        startActivity(
            Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, "application/vnd.android.package-archive")
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        )
    }

    /**
     * The YouTube player is a native WebView. On Android TV the D-pad would
     * move focus into it and every remote key would go to the web page
     * instead of Flutter. The player is controlled from Flutter only, so the
     * WebView must never take focus.
     */
    private fun disableWebViewFocus(view: View) {
        if (view is WebView) {
            if (view.isFocusable) {
                view.isFocusable = false
                view.isFocusableInTouchMode = false
                view.descendantFocusability = ViewGroup.FOCUS_BLOCK_DESCENDANTS
                if (view.hasFocus()) view.clearFocus()
            }
            return
        }
        if (view is ViewGroup) {
            for (i in 0 until view.childCount) disableWebViewFocus(view.getChildAt(i))
        }
    }
}
