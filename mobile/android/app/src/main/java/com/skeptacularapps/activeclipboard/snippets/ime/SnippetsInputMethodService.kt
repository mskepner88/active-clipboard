package com.skeptacularapps.activeclipboard.snippets.ime

import android.inputmethodservice.InputMethodService
import android.view.View
import android.view.inputmethod.EditorInfo
import androidx.compose.ui.platform.ComposeView
import androidx.compose.ui.platform.ViewCompositionStrategy
import androidx.lifecycle.setViewTreeLifecycleOwner
import androidx.lifecycle.setViewTreeViewModelStoreOwner
import androidx.savedstate.setViewTreeSavedStateRegistryOwner
import com.skeptacularapps.activeclipboard.snippets.SnippetsApplication
import com.skeptacularapps.activeclipboard.snippets.core.recordInsert
import com.skeptacularapps.activeclipboard.snippets.ui.SnippetsTheme

/**
 * Snippet keyboard. It inserts text the user already saved. It does not use the
 * network and it does not read the clipboard.
 */
class SnippetsInputMethodService : InputMethodService() {
    private var lifecycleOwner: KeyboardLifecycleOwner? = null

    override fun onCreateInputView(): View {
        val owner = KeyboardLifecycleOwner()
        lifecycleOwner?.destroy()
        lifecycleOwner = owner
        owner.create()
        val repository = (application as SnippetsApplication).repository
        val view = ComposeView(this).apply {
            setViewCompositionStrategy(ViewCompositionStrategy.DisposeOnDetachedFromWindow)
            setViewTreeLifecycleOwner(owner)
            setViewTreeViewModelStoreOwner(owner)
            setViewTreeSavedStateRegistryOwner(owner)
            setContent {
                SnippetsTheme {
                    KeyboardScreen(
                        initial = repository.load(),
                        onInsert = { text ->
                            currentInputConnection?.commitText(text, 1)
                            val next = repository.load().recordInsert()
                            repository.save(next)
                        },
                        onBackspace = {
                            currentInputConnection?.deleteSurroundingText(1, 0)
                        },
                        onSwitchKeyboard = { switchToNextInputMethod(false) },
                    )
                }
            }
        }
        owner.resume()
        return view
    }

    override fun onStartInputView(info: EditorInfo?, restarting: Boolean) {
        super.onStartInputView(info, restarting)
        lifecycleOwner?.resume()
    }

    override fun onFinishInputView(finishingInput: Boolean) {
        lifecycleOwner?.pause()
        super.onFinishInputView(finishingInput)
    }

    override fun onDestroy() {
        lifecycleOwner?.destroy()
        lifecycleOwner = null
        super.onDestroy()
    }
}
