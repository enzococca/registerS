package com.enzo.registers

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.material3.Surface
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.lifecycle.ViewModelStore
import androidx.lifecycle.ViewModelStoreOwner
import androidx.lifecycle.viewmodel.compose.LocalViewModelStoreOwner
import androidx.lifecycle.viewmodel.compose.viewModel
import com.enzo.registers.library.RecordingFile
import com.enzo.registers.ui.EditorScreen
import com.enzo.registers.ui.HomeScreen
import com.enzo.registers.ui.HomeViewModel
import com.enzo.registers.ui.theme.RegisterSTheme
import java.io.File

sealed interface Screen {
    data object Home : Screen
    data class Editor(val file: RecordingFile) : Screen
}

class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            RegisterSTheme {
                // Only the editor's file path survives process death.
                var editorPath by rememberSaveable { mutableStateOf<String?>(null) }
                val screen: Screen = editorPath?.let { Screen.Editor(RecordingFile(File(it))) } ?: Screen.Home
                Surface {
                    when (screen) {
                        Screen.Home -> {
                            val vm: HomeViewModel = viewModel()
                            HomeScreen(vm = vm, onOpen = { editorPath = it.file.path })
                        }
                        is Screen.Editor -> {
                            BackHandler { editorPath = null }
                            // Own store so the editor's ViewModel (and its player) dies with the screen.
                            val owner = remember(screen.file.file.path) {
                                object : ViewModelStoreOwner { override val viewModelStore = ViewModelStore() }
                            }
                            DisposableEffect(owner) { onDispose { owner.viewModelStore.clear() } }
                            CompositionLocalProvider(LocalViewModelStoreOwner provides owner) {
                                EditorScreen(file = screen.file, onBack = { editorPath = null })
                            }
                        }
                    }
                }
            }
        }
    }
}
