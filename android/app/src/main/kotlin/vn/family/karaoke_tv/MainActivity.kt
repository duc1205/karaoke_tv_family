package vn.family.karaoke_tv

import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.view.ViewTreeObserver
import android.webkit.WebView
import io.flutter.embedding.android.FlutterActivity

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
