package com.skeptacularapps.activeclipboard.snippets.core

data class SecretFinding(
    val kind: String,
    val start: Int,
    val end: Int,
)

/**
 * Same token patterns as `PrivacyFilter` on the Mac. The keyboard shows the mask.
 * The stored snippet body is left intact so a tap can still insert it.
 */
object SecretMask {
    private data class Pattern(val kind: String, val regex: Regex, val group: Int)

    private val patterns = listOf(
        Pattern("privateKey", Regex("""(?s)-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----"""), 0),
        Pattern("awsAccessKey", Regex("""\b(?:AKIA|ASIA)[0-9A-Z]{16}\b"""), 0),
        Pattern("githubToken", Regex("""\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{20,}\b"""), 0),
        Pattern("githubFineGrained", Regex("""\bgithub_pat_[A-Za-z0-9_]{20,}\b"""), 0),
        Pattern("slackToken", Regex("""\bxox[baprs]-[A-Za-z0-9-]{10,}\b"""), 0),
        Pattern("stripeSecret", Regex("""\b(?:sk|rk)_live_[A-Za-z0-9]{16,}\b"""), 0),
        Pattern("openaiKey", Regex("""\bsk-[A-Za-z0-9]{20,}\b"""), 0),
        Pattern("googleAPIKey", Regex("""\bAIza[0-9A-Za-z\-_]{35}\b"""), 0),
        Pattern("jwt", Regex("""\beyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{8,}\b"""), 0),
        Pattern("bearer", Regex("""(?i)\bbearer\s+([A-Za-z0-9\-._~+/]{16,}={0,2})"""), 1),
        Pattern("assignment", Regex("""(?i)\b(?:api[_-]?key|apikey|secret|access[_-]?token|auth[_-]?token|password|passwd)\b\s*[:=]\s*["']?([A-Za-z0-9_\-+/=]{12,})"""), 1),
    )

    fun detect(text: String): List<SecretFinding> {
        if (text.trim().isEmpty()) return emptyList()
        val findings = mutableListOf<SecretFinding>()
        for (pattern in patterns) {
            for (match in pattern.regex.findAll(text)) {
                val range = if (pattern.group == 0) {
                    match.range
                } else {
                    match.groups[pattern.group]?.range ?: continue
                }
                if (range.first < 0 || range.isEmpty()) continue
                findings += SecretFinding(pattern.kind, range.first, range.last + 1)
            }
        }
        findings.sortWith(compareBy<SecretFinding> { it.start }.thenByDescending { it.end - it.start })
        val kept = mutableListOf<SecretFinding>()
        var coveredUntil = -1
        for (finding in findings) {
            if (finding.start < coveredUntil) continue
            kept += finding
            coveredUntil = finding.end
        }
        return kept
    }

    fun mask(text: String): String {
        val findings = detect(text)
        if (findings.isEmpty()) return text
        val result = StringBuilder(text)
        for (finding in findings.asReversed()) {
            result.replace(finding.start, finding.end, KeyboardPolicy.mask)
        }
        return result.toString()
    }
}
