@file:OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)

package com.skeptacularapps.activeclipboard.snippets.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FloatingActionButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.unit.dp
import com.skeptacularapps.activeclipboard.snippets.Brand
import com.skeptacularapps.activeclipboard.snippets.LibraryViewModel
import com.skeptacularapps.activeclipboard.snippets.core.ContextPack
import com.skeptacularapps.activeclipboard.snippets.core.HandoffSection
import com.skeptacularapps.activeclipboard.snippets.core.LibraryEditing
import com.skeptacularapps.activeclipboard.snippets.core.PackItem
import com.skeptacularapps.activeclipboard.snippets.core.PackTemplate
import com.skeptacularapps.activeclipboard.snippets.core.SecretMask
import com.skeptacularapps.activeclipboard.snippets.core.Snippet
import com.skeptacularapps.activeclipboard.snippets.core.SnippetDrafting
import com.skeptacularapps.activeclipboard.snippets.core.SnippetPreview
import com.skeptacularapps.activeclipboard.snippets.core.TipJarNudge
import com.skeptacularapps.activeclipboard.snippets.core.freshID
import com.skeptacularapps.activeclipboard.snippets.core.nowIso
import com.skeptacularapps.activeclipboard.snippets.core.nudgeIsEligible
import java.time.Instant

private enum class Tab { Snippets, Packs, Settings }

private sealed interface Screen {
    data object List : Screen
    data class SnippetEditor(val existing: Snippet?, val seedBody: String?) : Screen
    data class PackEditor(val existing: ContextPack?) : Screen
}

@Composable
fun AppRoot(
    model: LibraryViewModel,
    onExport: () -> Unit,
    onImport: () -> Unit,
    onPasteClipboard: () -> String?,
    onOpenCoffee: () -> Unit,
    onOpenTokenMonitor: () -> Unit,
) {
    var tab by remember { mutableStateOf(Tab.Snippets) }
    var screen by remember { mutableStateOf<Screen>(Screen.List) }
    val library = model.library

    Scaffold(
        floatingActionButton = {
            if (screen is Screen.List && tab != Tab.Settings) {
                FloatingActionButton(onClick = {
                    screen = if (tab == Tab.Packs) Screen.PackEditor(null) else Screen.SnippetEditor(null, null)
                }) {
                    Icon(Icons.Default.Add, contentDescription = "Add")
                }
            }
        },
        bottomBar = {
            if (screen is Screen.List) {
                NavigationBar {
                    NavigationBarItem(selected = tab == Tab.Snippets, onClick = { tab = Tab.Snippets }, label = { Text("Snippets") }, icon = { Text("Aa") })
                    NavigationBarItem(selected = tab == Tab.Packs, onClick = { tab = Tab.Packs }, label = { Text("Packs") }, icon = { Text("#") })
                    NavigationBarItem(selected = tab == Tab.Settings, onClick = { tab = Tab.Settings }, label = { Text("Settings") }, icon = { Text("…") })
                }
            }
        },
    ) { padding ->
        when (val current = screen) {
            is Screen.SnippetEditor -> SnippetEditor(
                padding = padding,
                existing = current.existing,
                seedBody = current.seedBody,
                flagged = current.existing?.let { LibraryEditing.isFlagged(library, it.id) } ?: false,
                onCancel = { screen = Screen.List },
                onSave = { draft ->
                    model.saveSnippet(draft)
                    screen = Screen.List
                },
                onDelete = current.existing?.let { snippet ->
                    {
                        model.deleteSnippet(snippet.id)
                        screen = Screen.List
                    }
                },
            )
            is Screen.PackEditor -> PackEditor(
                padding = padding,
                existing = current.existing,
                onCancel = { screen = Screen.List },
                onSave = {
                    model.savePack(it)
                    screen = Screen.List
                },
                onDelete = current.existing?.let { pack ->
                    {
                        model.deletePack(pack.id)
                        screen = Screen.List
                    }
                },
            )
            Screen.List -> when (tab) {
                Tab.Snippets -> SnippetList(
                    padding = padding,
                    model = model,
                    onOpen = { screen = Screen.SnippetEditor(it, null) },
                    onReviewPaste = { screen = Screen.SnippetEditor(null, it) },
                    onPasteClipboard = onPasteClipboard,
                    onOpenCoffee = {
                        model.dismissNudge()
                        onOpenCoffee()
                    },
                )
                Tab.Packs -> PackList(padding, library.packs, onOpen = { screen = Screen.PackEditor(it) })
                Tab.Settings -> SettingsPane(
                    padding = padding,
                    message = model.message,
                    onExport = onExport,
                    onImport = onImport,
                    onOpenCoffee = onOpenCoffee,
                    onOpenTokenMonitor = onOpenTokenMonitor,
                    onClearMessage = model::clearMessage,
                )
            }
        }
    }
}

@Composable
private fun SnippetList(
    padding: PaddingValues,
    model: LibraryViewModel,
    onOpen: (Snippet) -> Unit,
    onReviewPaste: (String) -> Unit,
    onPasteClipboard: () -> String?,
    onOpenCoffee: () -> Unit,
) {
    var paste by remember { mutableStateOf("") }
    val library = model.library
    LazyColumn(
        modifier = Modifier.fillMaxSize().padding(padding),
        contentPadding = PaddingValues(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        item {
            Text("Active Clipboard", style = MaterialTheme.typography.headlineSmall)
            Text("Snippets from ${Brand.displayName}", style = MaterialTheme.typography.bodyMedium)
        }
        if (library.nudgeIsEligible(Instant.now())) {
            item {
                Card(modifier = Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(TipJarNudge.message)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Button(onClick = onOpenCoffee) { Text(TipJarNudge.buyButtonTitle) }
                            TextButton(onClick = model::dismissNudge) { Text(TipJarNudge.dismissButtonTitle) }
                        }
                    }
                }
            }
        }
        item {
            Card(modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("Paste to save", style = MaterialTheme.typography.titleMedium)
                    Text("Paste text here and save it as a snippet. It stays on this phone.", style = MaterialTheme.typography.bodySmall)
                    OutlinedTextField(
                        value = paste,
                        onValueChange = { paste = it },
                        modifier = Modifier.fillMaxWidth(),
                        minLines = 3,
                        placeholder = { Text("Paste a prompt, a note, or a token") },
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        TextButton(onClick = { onPasteClipboard()?.let { paste = it } }) { Text("Paste clipboard") }
                        if (paste.isNotBlank()) {
                            TextButton(onClick = {
                                val draft = SnippetDrafting.fromPaste(paste, nowIso()) ?: return@TextButton
                                model.saveSnippet(draft)
                                paste = ""
                            }) { Text("Save") }
                            TextButton(onClick = {
                                val body = paste
                                paste = ""
                                onReviewPaste(body)
                            }) { Text("Review") }
                        }
                    }
                }
            }
        }
        items(LibraryEditing.sortedSnippets(library.snippets), key = { it.id }) { snippet ->
            val flagged = LibraryEditing.isFlagged(library, snippet.id)
            Card(modifier = Modifier.fillMaxWidth(), onClick = { onOpen(snippet) }) {
                Column(Modifier.padding(12.dp)) {
                    Text(snippet.title, style = MaterialTheme.typography.titleMedium)
                    Text(
                        SnippetPreview.subtitle(snippet.body, flagged),
                        fontFamily = FontFamily.Monospace,
                        style = MaterialTheme.typography.bodySmall,
                    )
                    if (flagged) {
                        Text("Secret", color = MaterialTheme.colorScheme.secondary, style = MaterialTheme.typography.labelMedium)
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SnippetEditor(
    padding: PaddingValues,
    existing: Snippet?,
    seedBody: String?,
    flagged: Boolean,
    onCancel: () -> Unit,
    onSave: (com.skeptacularapps.activeclipboard.snippets.core.PastedSnippetDraft) -> Unit,
    onDelete: (() -> Unit)?,
) {
    var title by remember { mutableStateOf(existing?.title ?: "") }
    var body by remember { mutableStateOf(existing?.body ?: seedBody.orEmpty()) }
    var tags by remember { mutableStateOf(existing?.tags?.joinToString(", ") ?: "") }
    var notes by remember { mutableStateOf(existing?.notes ?: "") }
    val detected = SecretMask.detect(body).isNotEmpty()
    var userFlag by remember { mutableStateOf(flagged || detected || (seedBody != null && SecretMask.detect(seedBody).isNotEmpty())) }
    Column(
        Modifier.fillMaxSize().padding(padding).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(if (existing == null) "New snippet" else "Edit snippet", style = MaterialTheme.typography.headlineSmall)
        OutlinedTextField(title, { title = it }, label = { Text("Title") }, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(body, { body = it }, label = { Text("Body") }, modifier = Modifier.fillMaxWidth(), minLines = 5)
        OutlinedTextField(tags, { tags = it }, label = { Text("Tags, comma separated") }, modifier = Modifier.fillMaxWidth())
        OutlinedTextField(notes, { notes = it }, label = { Text("Notes") }, modifier = Modifier.fillMaxWidth())
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Switch(checked = userFlag || detected, onCheckedChange = { userFlag = it }, enabled = !detected)
            Text(if (detected) "Detected token. The keyboard always masks this." else "Treat as secret")
        }
        Text("Keyboard preview: ${SnippetPreview.subtitle(body, userFlag || detected)}", fontFamily = FontFamily.Monospace)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Button(onClick = {
                val now = nowIso()
                val draft = if (existing == null) {
                    SnippetDrafting.make(title, body, SnippetDrafting.parseTags(tags), notes, userFlag, now)
                } else {
                    SnippetDrafting.edited(existing, title, body, SnippetDrafting.parseTags(tags), notes, userFlag, now)
                }
                onSave(draft)
            }) { Text("Save") }
            TextButton(onClick = onCancel) { Text("Cancel") }
            if (onDelete != null) TextButton(onClick = onDelete) { Text("Delete") }
        }
    }
}

@Composable
private fun PackList(padding: PaddingValues, packs: List<ContextPack>, onOpen: (ContextPack) -> Unit) {
    LazyColumn(Modifier.fillMaxSize().padding(padding), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { Text("Context packs", style = MaterialTheme.typography.headlineSmall) }
        if (packs.isEmpty()) {
            item { Text("A pack becomes one Markdown block in the keyboard.") }
        }
        items(packs, key = { it.id }) { pack ->
            Card(modifier = Modifier.fillMaxWidth(), onClick = { onOpen(pack) }) {
                Column(Modifier.padding(12.dp)) {
                    Text(pack.title, style = MaterialTheme.typography.titleMedium)
                    Text(PackTemplate.title(pack.template), style = MaterialTheme.typography.bodySmall)
                    Text(SnippetPreview.packSubtitle(pack), style = MaterialTheme.typography.bodySmall)
                }
            }
        }
    }
}

@Composable
private fun PackEditor(
    padding: PaddingValues,
    existing: ContextPack?,
    onCancel: () -> Unit,
    onSave: (ContextPack) -> Unit,
    onDelete: (() -> Unit)?,
) {
    var title by remember { mutableStateOf(existing?.title ?: "") }
    var template by remember { mutableStateOf(existing?.template ?: PackTemplate.plainBundle) }
    var notes by remember { mutableStateOf(existing?.notes ?: "") }
    var items by remember { mutableStateOf(existing?.items ?: listOf(PackItem(freshID(), "", "", section = "sources"))) }
    LazyColumn(Modifier.fillMaxSize().padding(padding), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        item { Text(if (existing == null) "New pack" else "Edit pack", style = MaterialTheme.typography.headlineSmall) }
        item { OutlinedTextField(title, { title = it }, label = { Text("Title") }, modifier = Modifier.fillMaxWidth()) }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                TextButton(onClick = { template = PackTemplate.plainBundle }) { Text(if (template == PackTemplate.plainBundle) "Plain bundle ✓" else "Plain bundle") }
                TextButton(onClick = { template = PackTemplate.handoffTaskRecord }) { Text(if (template == PackTemplate.handoffTaskRecord) "Handoff ✓" else "Handoff") }
            }
        }
        item { OutlinedTextField(notes, { notes = it }, label = { Text("Notes") }, modifier = Modifier.fillMaxWidth()) }
        items(items.indices.toList()) { index ->
            val item = items[index]
            Card {
                Column(Modifier.padding(8.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    OutlinedTextField(item.title, { value -> items = items.replace(index) { it.copy(title = value) } }, label = { Text("Item title") }, modifier = Modifier.fillMaxWidth())
                    OutlinedTextField(item.body, { value -> items = items.replace(index) { it.copy(body = value) } }, label = { Text("Item body") }, modifier = Modifier.fillMaxWidth(), minLines = 3)
                    if (template == PackTemplate.handoffTaskRecord) {
                        Text("Section: ${HandoffSection.heading(item.section ?: "sources")}")
                        Row {
                            HandoffSection.order.forEach { (raw, heading) ->
                                TextButton(onClick = { items = items.replace(index) { it.copy(section = raw) } }) {
                                    Text(if (item.section == raw || (item.section == null && raw == "sources")) heading else heading.take(4))
                                }
                            }
                        }
                    }
                    TextButton(onClick = { items = items.filterIndexed { itemIndex, _ -> itemIndex != index } }) { Text("Remove item") }
                }
            }
        }
        item {
            TextButton(onClick = { items = items + PackItem(freshID(), "", "", section = "outcome") }) { Text("Add item") }
        }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = {
                    val now = nowIso()
                    onSave(
                        ContextPack(
                            id = existing?.id ?: freshID(),
                            title = title.ifBlank { "Pack" },
                            template = template,
                            items = items.filter { it.body.isNotBlank() || it.title.isNotBlank() },
                            notes = notes,
                            createdAt = existing?.createdAt ?: now,
                            updatedAt = now,
                        )
                    )
                }) { Text("Save") }
                TextButton(onClick = onCancel) { Text("Cancel") }
                if (onDelete != null) TextButton(onClick = onDelete) { Text("Delete") }
            }
        }
    }
}

@Composable
private fun SettingsPane(
    padding: PaddingValues,
    message: String?,
    onExport: () -> Unit,
    onImport: () -> Unit,
    onOpenCoffee: () -> Unit,
    onOpenTokenMonitor: () -> Unit,
    onClearMessage: () -> Unit,
) {
    LazyColumn(Modifier.fillMaxSize().padding(padding), contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { Text("Settings", style = MaterialTheme.typography.headlineSmall) }
        item {
            Text("Turn on the Active Clipboard keyboard in system settings, then switch to it from a text field. It inserts snippets you save here. It does not use the network, and this app does not ask for an internet permission.")
        }
        item {
            Text("Import and export a JSON file to move snippets to and from the Mac app. The file includes Markdown for each snippet, which is what the Mac app stores.")
        }
        item {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Button(onClick = onExport) { Text("Export JSON") }
                TextButton(onClick = onImport) { Text("Import") }
            }
        }
        if (message != null) {
            item {
                Text(message)
                TextButton(onClick = onClearMessage) { Text("Dismiss") }
            }
        }
        item {
            Card {
                Column(Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(Brand.displayName, style = MaterialTheme.typography.titleMedium)
                    Button(onClick = onOpenCoffee) { Text(Brand.buyMeACoffeeMenuTitle) }
                    TextButton(onClick = onOpenTokenMonitor) { Text("${Brand.alsoFromMenuTitle}: ${Brand.tokenUsageMonitorName}") }
                    Text("Nothing you type is uploaded. Buy Me a Coffee opens in the browser.", style = MaterialTheme.typography.bodySmall)
                }
            }
        }
    }
}

private fun List<PackItem>.replace(index: Int, block: (PackItem) -> PackItem): List<PackItem> =
    mapIndexed { itemIndex, item -> if (itemIndex == index) block(item) else item }
