package com.skeptacularapps.activeclipboard.snippets.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

val Teal = Color(0xFF0F6E6B)
val Paper = Color(0xFFF6F3EC)
val Coffee = Color(0xFF8A5A00)

@Composable
fun SnippetsTheme(content: @Composable () -> Unit) {
    val scheme = if (isSystemInDarkTheme()) {
        darkColorScheme(
            primary = Color(0xFF8FD0CC),
            onPrimary = Color(0xFF083331),
            background = Color(0xFF121614),
            surface = Color(0xFF1C2422),
            secondary = Color(0xFFE2B15A),
        )
    } else {
        lightColorScheme(
            primary = Teal,
            onPrimary = Color.White,
            background = Paper,
            surface = Color.White,
            secondary = Coffee,
        )
    }
    MaterialTheme(colorScheme = scheme, content = content)
}
