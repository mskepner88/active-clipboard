package com.skeptacularapps.activeclipboard.snippets

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import com.skeptacularapps.activeclipboard.snippets.core.ContextPack
import com.skeptacularapps.activeclipboard.snippets.core.LibraryEditing
import com.skeptacularapps.activeclipboard.snippets.core.PastedSnippetDraft
import com.skeptacularapps.activeclipboard.snippets.core.SnippetExchange
import com.skeptacularapps.activeclipboard.snippets.core.StoredLibrary
import com.skeptacularapps.activeclipboard.snippets.core.noteAppLaunch
import com.skeptacularapps.activeclipboard.snippets.core.nowIso

class LibraryViewModel(private val repository: LibraryRepository) : ViewModel() {
    var library by mutableStateOf(openLibrary())
        private set
    var message by mutableStateOf<String?>(null)
        private set

    fun refresh() {
        library = repository.load()
    }

    fun clearMessage() {
        message = null
    }

    fun saveSnippet(draft: PastedSnippetDraft) {
        update { LibraryEditing.upsert(it, draft) }
    }

    fun deleteSnippet(id: String) {
        update { LibraryEditing.deleteSnippet(it, id) }
    }

    fun savePack(pack: ContextPack) {
        update { LibraryEditing.upsertPack(it, pack) }
    }

    fun deletePack(id: String) {
        update { LibraryEditing.deletePack(it, id) }
    }

    fun dismissNudge() {
        update { it.copy(coffeeNudgeDismissedForever = true) }
    }

    fun exportJson(): String = SnippetExchange.exportData(library)

    fun importText(text: String) {
        try {
            val merged = SnippetExchange.merging(text, library)
            repository.save(merged)
            library = merged
            message = "Imported snippets."
        } catch (error: Exception) {
            message = error.message ?: "Could not import that file."
        }
    }

    private fun update(block: (StoredLibrary) -> StoredLibrary) {
        val next = block(library)
        repository.save(next)
        library = next
    }

    private fun openLibrary(): StoredLibrary {
        val opened = repository.load().noteAppLaunch(nowIso())
        repository.save(opened)
        return opened
    }

    companion object {
        fun factory(repository: LibraryRepository): ViewModelProvider.Factory =
            object : ViewModelProvider.Factory {
                @Suppress("UNCHECKED_CAST")
                override fun <T : ViewModel> create(modelClass: Class<T>): T {
                    return LibraryViewModel(repository) as T
                }
            }
    }
}
