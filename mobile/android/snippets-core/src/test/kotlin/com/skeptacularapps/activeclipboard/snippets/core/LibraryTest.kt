package com.skeptacularapps.activeclipboard.snippets.core

import kotlinx.serialization.encodeToString
import java.io.File
import java.time.Instant
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith
import kotlin.test.assertFalse
import kotlin.test.assertTrue

class LibraryTest {
    @Test
    fun keyboardHasNoNetworkAndTheBrandUrlsStayOutOfTheInputMethod() {
        assertFalse(KeyboardPolicy.requestsOpenAccess)
        assertFalse(KeyboardPolicy.usesNetwork)
        assertEquals("com.skeptacularapps.activeclipboard.snippets", KeyboardPolicy.packageName)
        val manifest = repoFile("mobile/android/app/src/main/AndroidManifest.xml").readText()
        val internet = manifest.lines().filter { it.contains("android.permission.INTERNET") }
        assertEquals(1, internet.size)
        assertTrue(internet.single().contains("tools:node=\"remove\""))
        assertTrue(manifest.contains("android.permission.BIND_INPUT_METHOD"))
        val ime = repoFile("mobile/android/app/src/main/java/com/skeptacularapps/activeclipboard/snippets/ime").walkTopDown()
            .filter { it.extension == "kt" }
            .joinToString("\n") { it.readText() }
        assertFalse(ime.contains("buymeacoffee", ignoreCase = true))
        assertFalse(ime.contains("ko-fi", ignoreCase = true))
        assertFalse(ime.contains("kofi", ignoreCase = true))
        assertFalse(ime.contains("token-usage-monitor"))
        assertFalse(ime.contains("http://"))
        assertFalse(ime.contains("https://"))
        assertFalse(ime.contains("INTERNET"))
    }

    @Test
    fun detectedAndFlaggedSecretsAreMasked() {
        val samples = listOf(
            "AKIAIOSFODNN7EXAMPLE" to "awsAccessKey",
            "ghp_" + "a".repeat(36) to "githubToken",
            "sk-" + "b".repeat(32) to "openaiKey",
            "sk_live_" + "c".repeat(24) to "stripeSecret",
            "xoxb-1234567890-abcdefghij" to "slackToken",
            "api_key=abcd1234WXYZ99" to "assignment",
            "Bearer abcdefghijklmnop" to "bearer",
        )
        for ((text, kind) in samples) {
            val findings = SecretMask.detect(text)
            assertTrue(findings.isNotEmpty(), text)
            assertEquals(kind, findings.first().kind, text)
            val masked = SecretMask.mask(text)
            assertFalse(masked.contains(text.takeLast(8)), masked)
            assertTrue(masked.contains(KeyboardPolicy.mask))
        }
        val key = """
            -----BEGIN PRIVATE KEY-----
            abcdefghijklmnop
            -----END PRIVATE KEY-----
        """.trimIndent()
        assertEquals("privateKey", SecretMask.detect(key).first().kind)
        assertFalse(SecretMask.mask(key).contains("BEGIN PRIVATE KEY"))
        assertTrue(SecretMask.detect("my password is correct").isEmpty())
        assertTrue(SecretMask.detect("api_key=abcd").isEmpty())
        assertEquals(KeyboardPolicy.mask, SnippetPreview.subtitle("hunter2", flaggedSecret = true))
        assertEquals("Ship the panel", SnippetPreview.subtitle("Ship the panel", flaggedSecret = false))
    }

    @Test
    fun pasteOfferAndSearch() {
        assertEquals(null, SnippetDrafting.fromPaste("  \n", now = "2026-10-16T15:04:00Z"))
        val draft = SnippetDrafting.fromPaste("Ship the panel\nDetails here", now = "2026-10-16T15:04:00Z")
        assertEquals("Ship the panel", draft?.snippet?.title)
        assertEquals(false, draft?.flaggedSecret)
        val leaked = SnippetDrafting.fromPaste("token AKIAIOSFODNN7EXAMPLE", now = "2026-10-16T15:04:00Z")
        assertEquals(true, leaked?.flaggedSecret)
        var library = StoredLibrary()
        library = LibraryEditing.upsert(library, SnippetDrafting.make("Door code", "hunter2", userFlag = true, now = "2026-10-16T15:04:00Z"))
        library = LibraryEditing.upsert(library, SnippetDrafting.make("Greeting", "hello hunter", userFlag = false, now = "2026-10-16T15:03:50Z"))
        assertEquals(listOf("Greeting"), LibraryEditing.matchingSnippets(library, "hunter").map { it.title })
        assertEquals(listOf("Door code"), LibraryEditing.matchingSnippets(library, "door").map { it.title })
        assertFalse(SnippetPreview.searchText(library.snippets.first { it.title == "Door code" }, true).contains("hunter2"))
    }

    @Test
    fun variablesDoNotReadAClipboardAndPacksMatchTheMacShape() {
        val snippet = LibrarySeed.sample("2026-10-16T15:04:00Z", "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")
        assertEquals(listOf("requester", "outcome"), SnippetText.userVariableNames(snippet.body))
        val rendered = SnippetText.render(
            snippet.body,
            values = mapOf("requester" to "Ada", "outcome" to "Ship it"),
            now = Instant.parse("2026-10-16T15:04:00Z"),
        )
        assertTrue(rendered.contains("Requester: Ada"))
        assertTrue(rendered.contains("Date: 2026-10-16"))
        assertFalse(rendered.contains("{{requester}}"))
        assertTrue(rendered.contains("{{clipboard}}").not())
        val pack = ContextPack(
            id = "11111111-1111-1111-1111-111111111111",
            title = "Research",
            template = PackTemplate.plainBundle,
            items = listOf(
                PackItem(
                    id = "22222222-2222-2222-2222-222222222222",
                    title = "Alpha",
                    body = "Alpha body",
                    sourceApp = "Safari",
                    capturedAt = "2026-10-16T15:04:00Z",
                )
            ),
            notes = "",
            createdAt = "2026-10-16T15:06:00Z",
            updatedAt = "2026-10-16T15:06:00Z",
        )
        val text = PackRender.render(pack)
        assertTrue(text.startsWith("# Research\n"))
        assertTrue(text.contains("## Alpha"))
        assertTrue(text.contains("Alpha body"))
        assertTrue(text.contains("_Safari · 2026-10-16 15:04 GMT_"))
        val secretPack = pack.copy(items = listOf(pack.items[0].copy(body = "AKIAIOSFODNN7EXAMPLE")))
        assertTrue(SnippetPreview.packShowsMask(secretPack))
        assertEquals(KeyboardPolicy.mask, SnippetPreview.packSubtitle(secretPack))
    }

    @Test
    fun exchangeFixtureRoundTripsAndImportDoesNotResetTheNudge() {
        val fixture = repoFile("mobile/fixtures/exchange.json").readText()
        var library = StoredLibrary(successfulInsertCount = 4, tipNudgeDismissedForever = true)
        library = SnippetExchange.merging(fixture, library)
        assertEquals(4, library.successfulInsertCount)
        assertTrue(library.tipNudgeDismissedForever)
        assertEquals(1, library.snippets.size)
        assertTrue(LibraryEditing.isFlagged(library, "550E8400-E29B-41D4-A716-446655440000"))
        assertEquals(KeyboardPolicy.mask, SnippetPreview.subtitle(library.snippets[0].body, true))
        assertEquals("Research", library.packs.single().title)
        val exported = SnippetExchange.exportData(library)
        val again = SnippetExchange.merging(exported, StoredLibrary())
        assertEquals(library.snippets[0].id, again.snippets[0].id)
        val markdown = SnippetText.serializeMarkdown(library.snippets[0])
        val parsed = SnippetText.parseMarkdown(markdown, library.snippets[0].filename, library.snippets[0].createdAt)
        assertEquals(library.snippets[0].title, parsed.title)
        assertEquals(library.snippets[0].body, parsed.body)
        assertEquals(library.snippets[0].tags, parsed.tags)
        val kept = SnippetDrafting.make("Keep me", "local", now = "2026-10-16T15:04:00Z")
        var merged = LibraryEditing.upsert(StoredLibrary(), kept)
        val imported = Snippet(
            id = "33333333-3333-3333-3333-333333333333",
            title = "From Mac",
            body = "hello from the mac",
            createdAt = "2026-10-16T15:04:00Z",
            updatedAt = "2026-10-16T15:04:00Z",
            filename = "from-mac.md",
        )
        merged = SnippetExchange.merging(LibraryJson.json.encodeToString(listOf(imported)), merged)
        assertEquals(2, merged.snippets.size)
        val leaked = imported.copy(
            id = "44444444-4444-4444-4444-444444444444",
            title = "Token",
            body = "AKIAIOSFODNN7EXAMPLE",
            filename = "token.md",
        )
        merged = SnippetExchange.merging(LibraryJson.json.encodeToString(leaked), merged)
        assertTrue(LibraryEditing.isFlagged(merged, leaked.id))
        assertFailsWith<ExchangeException> {
            SnippetExchange.merging("""{"format":"other","version":1}""", StoredLibrary())
        }
    }

    @Test
    fun nudgeMatchesTheMacClockAndSeedRunsOnce() {
        val start = Instant.parse("2026-10-16T15:04:00Z")
        var library = StoredLibrary().noteAppLaunch(nowIso(start))
        assertEquals(1, library.snippets.size)
        assertEquals("Task handoff", library.snippets[0].title)
        assertFalse(library.nudgeIsEligible(start))
        library = library.copy(snippets = emptyList()).noteAppLaunch(nowIso(start.plusSeconds(10)))
        assertTrue(library.snippets.isEmpty())
        library = library.copy(successfulInsertCount = TipJarNudge.pasteThreshold)
        assertTrue(library.nudgeIsEligible(start))
        library = library.copy(successfulInsertCount = 0, tipNudgeDismissedForever = false)
        assertTrue(library.nudgeIsEligible(start.plusMillis(TipJarNudge.dayThreshold.toLong() * TipJarNudge.dayLengthMillis)))
        assertFalse(library.copy(tipNudgeDismissedForever = true).nudgeIsEligible(fourteenDaysAfter(start)))
        val encoded = LibraryStore.encode(library.recordInsert())
        assertEquals(1, LibraryStore.decode(encoded).successfulInsertCount)
        val legacy = LibraryStore.decode("""{"coffeeNudgeDismissedForever":true,"successfulInsertCount":2}""")
        assertTrue(legacy.tipNudgeDismissedForever)
        assertEquals(2, legacy.successfulInsertCount)
        val rewritten = LibraryStore.encode(legacy)
        assertTrue(rewritten.contains("tipNudgeDismissedForever"))
        assertFalse(rewritten.contains("coffeeNudgeDismissedForever"))
    }

    private fun repoFile(path: String): File {
        var dir = File(".").absoluteFile
        repeat(8) {
            val candidate = File(dir, path)
            if (candidate.exists()) return candidate
            dir = dir.parentFile ?: return@repeat
        }
        error("Could not find $path from ${File(".").absolutePath}")
    }
}
