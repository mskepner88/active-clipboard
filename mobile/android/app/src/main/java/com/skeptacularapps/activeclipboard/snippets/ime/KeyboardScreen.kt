package com.skeptacularapps.activeclipboard.snippets.ime

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.skeptacularapps.activeclipboard.snippets.core.ContextPack
import com.skeptacularapps.activeclipboard.snippets.core.KeyboardPolicy
import com.skeptacularapps.activeclipboard.snippets.core.LibraryEditing
import com.skeptacularapps.activeclipboard.snippets.core.PackRender
import com.skeptacularapps.activeclipboard.snippets.core.Snippet
import com.skeptacularapps.activeclipboard.snippets.core.SnippetPreview
import com.skeptacularapps.activeclipboard.snippets.core.SnippetText
import com.skeptacularapps.activeclipboard.snippets.core.StoredLibrary
import java.time.ZoneId

@Composable
fun KeyboardScreen(
    initial: StoredLibrary,
    onInsert: (String) -> Unit,
    onBackspace: () -> Unit,
    onSwitchKeyboard: () -> Unit,
) {
    var library by remember { mutableStateOf(initial) }
    var query by remember { mutableStateOf("") }
    var showingPacks by remember { mutableStateOf(false) }
    var fillSnippet by remember { mutableStateOf<Snippet?>(null) }
    var values by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var pendingSecret by remember { mutableStateOf<String?>(null) }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 260.dp, max = 320.dp)
            .background(MaterialTheme.colorScheme.surface)
            .padding(8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = { showingPacks = false }) { Text(if (!showingPacks) "Snippets" else "Snippets") }
            TextButton(onClick = { showingPacks = true }) { Text("Packs") }
            Text(
                "On this phone",
                style = MaterialTheme.typography.labelMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(top = 10.dp),
            )
        }
        when {
            pendingSecret != null -> {
                Text("Insert this secret? The keyboard will not show it.")
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = {
                        onInsert(pendingSecret.orEmpty())
                        pendingSecret = null
                    }) { Text("Insert") }
                    TextButton(onClick = { pendingSecret = null }) { Text("Cancel") }
                }
            }
            fillSnippet != null -> {
                val snippet = fillSnippet!!
                Text(snippet.title, style = MaterialTheme.typography.titleSmall)
                SnippetText.userVariableNames(snippet.body).forEach { name ->
                    OutlinedTextField(
                        value = values[name].orEmpty(),
                        onValueChange = { values = values + (name to it) },
                        label = { Text(name) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Button(onClick = {
                        val text = SnippetText.render(snippet.body, values, zone = ZoneId.systemDefault())
                        deliver(snippet.body, LibraryEditing.isFlagged(library, snippet.id), text, onInsert) {
                            pendingSecret = it
                        }
                        fillSnippet = null
                    }) { Text("Insert") }
                    TextButton(onClick = { fillSnippet = null }) { Text("Back") }
                }
            }
            else -> {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    placeholder = { Text("Search") },
                    singleLine = true,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.None),
                    modifier = Modifier.fillMaxWidth(),
                )
                LazyColumn(modifier = Modifier.height(180.dp).fillMaxWidth()) {
                    if (!showingPacks) {
                        val rows = LibraryEditing.matchingSnippets(library, query)
                        if (rows.isEmpty()) {
                            item { Text("No snippets yet. Add them in the Active Clipboard app.") }
                        }
                        items(rows, key = { it.id }) { snippet ->
                            val flagged = LibraryEditing.isFlagged(library, snippet.id)
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        if (SnippetText.needsFillIn(snippet)) {
                                            values = emptyMap()
                                            fillSnippet = snippet
                                        } else {
                                            val text = SnippetText.render(snippet.body, zone = ZoneId.systemDefault())
                                            deliver(snippet.body, flagged, text, onInsert) { pendingSecret = it }
                                        }
                                    }
                                    .padding(vertical = 6.dp),
                            ) {
                                Text(snippet.title, style = MaterialTheme.typography.titleSmall)
                                Text(
                                    SnippetPreview.subtitle(snippet.body, flagged),
                                    style = MaterialTheme.typography.bodySmall,
                                    fontFamily = FontFamily.Monospace,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    } else {
                        val rows = LibraryEditing.matchingPacks(library, query)
                        if (rows.isEmpty()) {
                            item { Text("No context packs yet.") }
                        }
                        items(rows, key = { it.id }) { pack ->
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { insertPack(pack, onInsert) { pendingSecret = it } }
                                    .padding(vertical = 6.dp),
                            ) {
                                Text(pack.title, style = MaterialTheme.typography.titleSmall)
                                Text(
                                    SnippetPreview.packSubtitle(pack),
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        }
                    }
                }
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TextButton(onClick = onBackspace) { Text("Delete") }
            TextButton(onClick = onSwitchKeyboard) { Text("Next keyboard") }
        }
    }
}

private fun deliver(
    body: String,
    flagged: Boolean,
    text: String,
    onInsert: (String) -> Unit,
    onConfirm: (String) -> Unit,
) {
    if (SnippetPreview.showsMask(body, flagged)) onConfirm(text) else onInsert(text)
}

private fun insertPack(pack: ContextPack, onInsert: (String) -> Unit, onConfirm: (String) -> Unit) {
    val text = PackRender.render(pack, java.time.ZoneId.systemDefault())
    if (SnippetPreview.packShowsMask(pack)) onConfirm(text) else onInsert(text)
}

/** Referenced so the keyboard binary keeps the no-network policy next to the UI. */
@Suppress("unused")
private val keyboardStaysOffline = KeyboardPolicy.usesNetwork
