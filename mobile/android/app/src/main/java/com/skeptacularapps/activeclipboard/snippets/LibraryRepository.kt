package com.skeptacularapps.activeclipboard.snippets

import android.app.Application
import com.skeptacularapps.activeclipboard.snippets.core.LibraryStore
import com.skeptacularapps.activeclipboard.snippets.core.StoredLibrary
import java.io.File

class SnippetsApplication : Application() {
    lateinit var repository: LibraryRepository
        private set

    override fun onCreate() {
        super.onCreate()
        repository = LibraryRepository(File(filesDir, "library.json"))
    }
}

class LibraryRepository(private val file: File) {
    @Synchronized
    fun load(): StoredLibrary {
        if (!file.exists()) return StoredLibrary()
        return LibraryStore.decode(file.readText())
    }

    @Synchronized
    fun save(library: StoredLibrary) {
        file.parentFile?.mkdirs()
        file.writeText(LibraryStore.encode(library))
    }
}
