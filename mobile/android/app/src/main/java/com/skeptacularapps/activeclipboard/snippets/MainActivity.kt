package com.skeptacularapps.activeclipboard.snippets

import android.content.ClipboardManager
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.activity.viewModels
import androidx.compose.runtime.LaunchedEffect
import com.skeptacularapps.activeclipboard.snippets.ui.AppRoot
import com.skeptacularapps.activeclipboard.snippets.ui.SnippetsTheme

class MainActivity : ComponentActivity() {
    private val model: LibraryViewModel by viewModels {
        LibraryViewModel.factory((application as SnippetsApplication).repository)
    }

    private var pendingExport: String? = null

    private val exportLauncher = registerForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        val json = pendingExport
        pendingExport = null
        if (uri == null || json == null) return@registerForActivityResult
        contentResolver.openOutputStream(uri)?.use { stream ->
            stream.write(json.toByteArray(Charsets.UTF_8))
        }
    }

    private val importLauncher = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri == null) return@registerForActivityResult
        val text = contentResolver.openInputStream(uri)?.use { it.readBytes().toString(Charsets.UTF_8) } ?: return@registerForActivityResult
        model.importText(text)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            SnippetsTheme {
                LaunchedEffect(Unit) { model.refresh() }
                AppRoot(
                    model = model,
                    onExport = {
                        pendingExport = model.exportJson()
                        exportLauncher.launch("active-clipboard-snippets.json")
                    },
                    onImport = {
                        importLauncher.launch(arrayOf("application/json", "text/plain", "text/markdown", "*/*"))
                    },
                    onPasteClipboard = { readClipboard() },
                    onOpenCoffee = { openExternal(Brand.buyMeACoffeeURL) },
                    onOpenTokenMonitor = { openExternal(Brand.alsoFromURL) },
                )
            }
        }
    }

    override fun onResume() {
        super.onResume()
        model.refresh()
    }

    private fun readClipboard(): String? {
        val clipboard = getSystemService(ClipboardManager::class.java) ?: return null
        return clipboard.primaryClip?.getItemAt(0)?.coerceToText(this)?.toString()
    }

    private fun openExternal(url: String) {
        startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
    }
}
