package com.midknightltd.returnwitness.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import com.midknightltd.returnwitness.logic.Phase
import com.midknightltd.returnwitness.logic.View

enum class MainTab(val key: String, val icon: String) {
    Home("tab.home", "home"),
    More("tab.more", "more_horiz");

    val title: String get() = S(key)
}

sealed interface Screen {
    data object Tour : Screen
    data object Setup : Screen
    data class Main(val tab: MainTab = MainTab.Home) : Screen
    data object GateScreen : Screen
    data class WhatGoesUpScreen(val ask: Boolean = false) : Screen
    data object LedgerScreen : Screen
    data object AboutScreen : Screen
    data object Kits : Screen
    data class KitEditor(val id: String? = null) : Screen
    data object NewRental : Screen
    data class RentalDesk(val id: String) : Screen
    data class Capture(val id: String, val phase: Phase, val manualSlot: Pair<String, View>? = null) : Screen
    data class Pairs(val id: String) : Screen
    data class Missing(val id: String) : Screen
    data class Marks(val id: String) : Screen
    data class SignOff(val id: String, val phase: Phase) : Screen
    data class Packet(val id: String) : Screen
    data object History : Screen
}

fun Screen.tab(): MainTab? = when (this) {
    is Screen.Main -> tab
    Screen.Tour, Screen.Setup -> null
    Screen.GateScreen, is Screen.WhatGoesUpScreen, Screen.LedgerScreen, Screen.AboutScreen -> MainTab.More
    else -> null
}

class NavState(initial: Screen) {
    val current: MutableState<Screen> = mutableStateOf(initial)
    private val stack = mutableListOf<Screen>()

    fun to(screen: Screen) {
        stack.add(current.value)
        current.value = screen
    }

    /** Following a rental step keeps Back pointed at the place the rental was opened. */
    fun advance(screen: Screen) {
        current.value = screen
    }

    @Composable
    internal fun ShowRentalScreen(screen: Screen, core: com.midknightltd.returnwitness.data.Core) {
        androidx.compose.runtime.key(screen) {
            when (screen) {
                Screen.Kits -> KitsScreen(core, this)
                is Screen.KitEditor -> KitEditorScreen(core, this, screen.id)
                Screen.NewRental -> NewRentalScreen(core, this)
                is Screen.RentalDesk -> RentalDeskScreen(core, this, screen.id)
                is Screen.Capture -> CaptureScreen(core, this, screen.id, screen.phase, screen.manualSlot)
                is Screen.Pairs -> PairsScreen(core, this, screen.id)
                is Screen.Missing -> MissingScreen(core, this, screen.id)
                is Screen.Marks -> MarksScreen(core, this, screen.id)
                is Screen.SignOff -> SignOffScreen(core, this, screen.id, screen.phase)
                is Screen.Packet -> PacketScreen(core, this, screen.id)
                Screen.History -> HistoryScreen(core, this)
                else -> Unit
            }
        }
    }

    fun back(): Boolean {
        if (stack.isNotEmpty()) {
            current.value = stack.removeAt(stack.size - 1)
            return true
        }
        return false
    }

    /**
     * Where the system Back goes: the screen before this one; with none, Home tab; on Home (and the first
     * run screens) null, so the system closes the app as on any Android app.
     */
    fun backTarget(): Screen? {
        if (stack.isNotEmpty()) return stack.last()
        val c = current.value
        if (c is Screen.Tour || c is Screen.Setup) return null
        if (c is Screen.Main && c.tab == MainTab.Home) return null
        return Screen.Main(MainTab.Home)
    }

    /** The system Back. True when the app took it. */
    fun systemBack(): Boolean {
        if (back()) return true
        val to = backTarget() ?: return false
        replace(to)
        return true
    }

    fun replace(screen: Screen) {
        stack.clear()
        current.value = screen
    }
}

/**
 * The stack lives in [core] (navHolder) with the screen it started on, so an activity made again with the same start
 * opens on the screen it was on, not the first tab. A different start screen gets a new stack.
 */
@Composable
fun rememberNavState(initial: Screen = Screen.Main(MainTab.Home), core: com.midknightltd.returnwitness.data.Core? = null): NavState {
    return remember {
        val kept = core?.navHolder as? Pair<*, *>
        (kept?.takeIf { it.first == initial }?.second as? NavState) ?: NavState(initial).also { core?.navHolder = initial to it }
    }
}
