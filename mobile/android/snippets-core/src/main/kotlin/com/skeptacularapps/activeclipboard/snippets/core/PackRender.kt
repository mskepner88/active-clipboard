package com.skeptacularapps.activeclipboard.snippets.core

import java.time.Instant
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

object PackRender {
    private val stampFormat = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm")

    fun render(pack: ContextPack, zone: ZoneId = ZoneOffset.UTC, includeEmptySections: Boolean = true): String {
        return when (pack.template) {
            PackTemplate.handoffTaskRecord -> renderHandoff(pack, zone, includeEmptySections)
            else -> renderPlain(pack, zone)
        }
    }

    private fun renderPlain(pack: ContextPack, zone: ZoneId): String {
        val lines = mutableListOf("# ${pack.title}", "")
        if (pack.notes.trim().isNotEmpty()) {
            lines += pack.notes.trim()
            lines += ""
        }
        for (item in pack.items) {
            lines += "## ${item.title}"
            lines += ""
            metaLine(item, zone)?.let {
                lines += it
                lines += ""
            }
            lines += item.body.trim()
            lines += ""
        }
        return finish(lines)
    }

    private fun renderHandoff(pack: ContextPack, zone: ZoneId, includeEmptySections: Boolean): String {
        val lines = mutableListOf("# ${pack.title}", "")
        if (pack.notes.trim().isNotEmpty()) {
            lines += pack.notes.trim()
            lines += ""
        }
        val grouped = pack.items.groupBy { it.section ?: "sources" }
        for ((raw, heading) in HandoffSection.order) {
            val items = grouped[raw].orEmpty()
            if (items.isEmpty() && !includeEmptySections) continue
            lines += "## $heading"
            lines += ""
            if (items.isEmpty()) {
                lines += "_None provided._"
                lines += ""
                continue
            }
            val showItemHeading = raw == "sources" || items.size > 1
            for (item in items) {
                if (showItemHeading) {
                    lines += "### ${item.title}"
                    lines += ""
                }
                metaLine(item, zone)?.let {
                    lines += it
                    lines += ""
                }
                lines += item.body.trim()
                lines += ""
            }
        }
        return finish(lines)
    }

    private fun metaLine(item: PackItem, zone: ZoneId): String? {
        val bits = mutableListOf<String>()
        if (!item.sourceApp.isNullOrEmpty()) bits += item.sourceApp
        item.capturedAt?.let { bits += formatTimestamp(it, zone) }
        if (bits.isEmpty()) return null
        return "_" + bits.joinToString(" · ") + "_"
    }

    fun formatTimestamp(iso: String, zone: ZoneId): String {
        val instant = Instant.parse(iso)
        val stamp = stampFormat.format(instant.atZone(zone))
        val abbr = if (zone.rules.getOffset(instant).totalSeconds == 0) "GMT" else zone.id
        return "$stamp $abbr"
    }

    private fun finish(lines: List<String>): String {
        var text = lines.joinToString("\n")
        while (text.endsWith("\n\n")) {
            text = text.dropLast(1)
        }
        if (!text.endsWith("\n")) text += "\n"
        return text
    }
}
