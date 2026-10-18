package com.skeptacularapps.activeclipboard.snippets.core

import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

object SnippetText {
    private val variable = Regex("""(?<!\{)\{\{\s*([A-Za-z_][A-Za-z0-9_]*)\s*\}\}""")
    private val builtins = setOf("clipboard", "date", "selection")
    private val dayFormat = DateTimeFormatter.ofPattern("yyyy-MM-dd")

    fun userVariableNames(template: String): List<String> {
        val seen = linkedSetOf<String>()
        for (match in variable.findAll(template)) {
            val name = match.groupValues[1]
            if (name !in builtins) seen += name
        }
        return seen.toList()
    }

    fun needsFillIn(snippet: Snippet): Boolean = userVariableNames(snippet.body).isNotEmpty()

    /**
     * `clipboard` and `selection` stay empty. The phone keyboard does not read the system clipboard.
     * Explicit values override builtins. Unknown names stay written as `{{name}}`.
     */
    fun render(
        template: String,
        values: Map<String, String> = emptyMap(),
        now: Instant = Instant.now(),
        zone: ZoneId = ZoneOffset.UTC,
    ): String {
        val matches = variable.findAll(template).toList().asReversed()
        var result = template
        for (match in matches) {
            val name = match.groupValues[1]
            val replacement = values[name] ?: builtin(name, now, zone) ?: match.value
            result = result.replaceRange(match.range, replacement)
        }
        return result
    }

    private fun builtin(name: String, now: Instant, zone: ZoneId): String? = when (name) {
        "clipboard", "selection" -> ""
        "date" -> dayFormat.format(now.atZone(zone))
        else -> null
    }

    fun filename(title: String, id: String): String {
        var slug = ""
        var pendingDash = false
        for (ch in title.lowercase()) {
            if (ch.isLetterOrDigit()) {
                if (pendingDash && slug.isNotEmpty()) slug += "-"
                pendingDash = false
                slug += ch
            } else {
                pendingDash = true
            }
        }
        val trimmed = slug.trim('-')
        val base = if (trimmed.isEmpty()) "snippet" else trimmed.take(40)
        // Match Swift `UUID.uuidString.prefix(8)`, which keeps the first eight characters.
        val swiftShort = id.lowercase().take(8)
        return "$base-$swiftShort.md"
    }

    fun serializeMarkdown(snippet: Snippet): String {
        val lines = listOf(
            "---",
            "id: ${snippet.id}",
            "title: ${yamlScalar(snippet.title)}",
            "tags: [${snippet.tags.joinToString(", ") { yamlScalar(it) }}]",
            "notes: ${yamlScalar(snippet.notes)}",
            "created: ${snippet.createdAt}",
            "updated: ${snippet.updatedAt}",
            "---",
            "",
            snippet.body,
        )
        var text = lines.joinToString("\n")
        if (!text.endsWith("\n")) text += "\n"
        return text
    }

    fun parseMarkdown(text: String, filename: String, now: String): Snippet {
        val normalized = text.replace("\r\n", "\n").replace("\r", "\n")
        val header: String?
        var body: String
        if (normalized.startsWith("---\n")) {
            val close = normalized.indexOf("\n---\n", startIndex = 4)
            if (close >= 0) {
                header = normalized.substring(4, close)
                body = normalized.substring(close + "\n---\n".length)
                if (body.startsWith("\n")) body = body.drop(1)
            } else {
                header = null
                body = normalized
            }
        } else {
            header = null
            body = normalized
        }
        if (body.endsWith("\n")) body = body.dropLast(1)
        val fields = mutableMapOf<String, String>()
        header?.split('\n')?.forEach { row ->
            val colon = row.indexOf(':')
            if (colon <= 0) return@forEach
            val key = row.substring(0, colon).trim()
            val value = row.substring(colon + 1).trim()
            if (key.isNotEmpty()) fields[key] = value
        }
        val id = fields["id"]?.takeIf { it.isNotBlank() } ?: freshID()
        val title = fields["title"]?.let { parseScalar(it) } ?: defaultTitle(filename)
        val notes = fields["notes"]?.let { parseScalar(it) } ?: ""
        val tags = fields["tags"]?.let { parseList(it) } ?: emptyList()
        val created = fields["created"] ?: now
        val updated = fields["updated"] ?: created
        return Snippet(
            id = id,
            title = title,
            body = body,
            tags = tags,
            notes = notes,
            createdAt = created,
            updatedAt = updated,
            filename = filename,
        )
    }

    private fun defaultTitle(filename: String): String {
        val base = filename.substringBeforeLast('.').ifEmpty { filename }
        return base.ifEmpty { "Snippet" }
    }

    private fun yamlScalar(value: String): String {
        val encoded = buildString {
            append('"')
            value.forEach { ch ->
                when (ch) {
                    '\\' -> append("\\\\")
                    '"' -> append("\\\"")
                    '\n' -> append("\\n")
                    '\r' -> append("\\r")
                    '\t' -> append("\\t")
                    else -> append(ch)
                }
            }
            append('"')
        }
        return encoded
    }

    private fun parseScalar(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.startsWith("\"")) {
            return decodeJsonString(trimmed)
        }
        return trimmed
    }

    private fun decodeJsonString(raw: String): String {
        if (raw.length < 2 || !raw.startsWith("\"") || !raw.endsWith("\"")) return raw
        val inner = raw.substring(1, raw.length - 1)
        val out = StringBuilder()
        var escaped = false
        for (ch in inner) {
            if (escaped) {
                when (ch) {
                    'n' -> out.append('\n')
                    'r' -> out.append('\r')
                    't' -> out.append('\t')
                    else -> out.append(ch)
                }
                escaped = false
            } else if (ch == '\\') {
                escaped = true
            } else {
                out.append(ch)
            }
        }
        return out.toString()
    }

    private fun parseList(raw: String): List<String> {
        val trimmed = raw.trim()
        if (!trimmed.startsWith("[") || !trimmed.endsWith("]")) {
            return if (trimmed.isEmpty()) emptyList() else listOf(parseScalar(trimmed))
        }
        val inner = trimmed.substring(1, trimmed.length - 1)
        if (inner.isBlank()) return emptyList()
        val items = mutableListOf<String>()
        val current = StringBuilder()
        var inQuotes = false
        var escaped = false
        for (ch in inner) {
            if (escaped) {
                current.append(ch)
                escaped = false
                continue
            }
            if (ch == '\\' && inQuotes) {
                current.append(ch)
                escaped = true
                continue
            }
            if (ch == '"') {
                current.append(ch)
                inQuotes = !inQuotes
                continue
            }
            if (ch == ',' && !inQuotes) {
                val piece = current.toString().trim()
                if (piece.isNotEmpty()) items += parseScalar(piece)
                current.clear()
                continue
            }
            current.append(ch)
        }
        val piece = current.toString().trim()
        if (piece.isNotEmpty()) items += parseScalar(piece)
        return items
    }
}

fun freshID(): String = java.util.UUID.randomUUID().toString().uppercase()

fun nowIso(instant: Instant = Instant.now()): String =
    DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss'Z'")
        .withZone(ZoneOffset.UTC)
        .format(instant)

fun sameID(left: String, right: String): Boolean = left.equals(right, ignoreCase = true)
