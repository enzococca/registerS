package com.enzo.registers.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

val RecordRed = Color(0xFFE53935)

private val LightScheme = lightColorScheme(
    primary = RecordRed,
    onPrimary = Color.White,
    secondary = Color(0xFF616161),
    onSecondary = Color.White,
    background = Color(0xFFFAFAFA),
    surface = Color.White,
)

private val DarkScheme = darkColorScheme(
    primary = RecordRed,
    onPrimary = Color.White,
    secondary = Color(0xFFBDBDBD),
    onSecondary = Color.Black,
    background = Color(0xFF121212),
    surface = Color(0xFF1C1C1E),
)

@Composable
fun RegisterSTheme(content: @Composable () -> Unit) {
    val scheme = if (isSystemInDarkTheme()) DarkScheme else LightScheme
    MaterialTheme(colorScheme = scheme, content = content)
}
