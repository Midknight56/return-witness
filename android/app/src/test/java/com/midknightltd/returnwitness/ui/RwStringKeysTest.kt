package com.midknightltd.returnwitness.ui

import com.midknightltd.returnwitness.logic.Shared
import com.midknightltd.returnwitness.logic.TestShared
import java.io.File
import org.junit.Before
import org.junit.Test
import kotlin.test.*

class RwStringKeysTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    @Test fun screenKeysExistAndTypedWordsCheckPasses() {
        val root = TestShared.dir.canonicalFile.parentFile
        val source = File(root, "android/app/src/main/java/com/midknightltd/returnwitness/ui")
        val tables = Shared.json("tables/strings.en.json") + Shared.json("tables/strings.domain.en.json")
        val files = listOf("Setup", "Home", "Kits", "KitEditor", "Capture", "Pairs", "Missing", "Marks", "SignOff", "Packet", "History")
            .map { File(source, "Screens$it.kt") } + listOf(File(source, "Camera.kt"), File(source, "Nav.kt"))
        val keyPattern = Regex("\"([a-z][a-z0-9_]*\\.[a-z][a-z0-9_.]+)\"")
        val keys = files.flatMap { file -> keyPattern.findAll(file.readText()).map { it.groupValues[1] }.toList() } +
            listOf("schema", "slots", "number", "wording", "signed", "reason_provided", "signatures_or_reason_required").map { "reason.$it" }
        assertTrue(keys.isNotEmpty())
        assertEquals(emptySet(), keys.toSet() - tables.keys)
        val script = File(root.parentFile, "hybrid-kit/android/tools/typed_words.py")
        val scan = ProcessBuilder("python", script.absolutePath, root.absolutePath).redirectErrorStream(true).start()
        val output = scan.inputStream.bufferedReader().use { it.readText() }
        assertEquals(0, scan.waitFor(), output)
    }
}
