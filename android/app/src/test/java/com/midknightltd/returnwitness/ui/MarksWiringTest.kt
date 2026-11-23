package com.midknightltd.returnwitness.ui

import com.midknightltd.returnwitness.logic.TestShared
import java.io.File
import org.junit.Test
import kotlin.test.*

class MarksWiringTest {
    @Test fun onlyTheMarksScreenCanCallThePersonAction() {
        val source = File(TestShared.dir.parentFile, "android/app/src/main/java/com/midknightltd/returnwitness")
        val files = listOf("ui", "data").flatMap { File(source, it).walkTopDown().filter { file -> file.extension == "kt" }.toList() }
        val calls = files.flatMap { file ->
            file.readLines().filter { ".reviewMark(" in it && "fun Core.reviewMark(" !in it }
                .map { file.name to it.trim() }
        }
        val (file, line) = calls.single()
        assertEquals("ScreensMarks.kt", file)
        assertContains(line, "onClick")
        val writes = files.filter { Regex("""\bsetMarkStatus\(""").containsMatchIn(it.readText()) }
        val dataWrite = writes.single()
        assertEquals("Rentals.kt", dataWrite.name)
        val action = dataWrite.readText().substringAfter("fun Core.reviewMark(").substringBefore("internal fun")
        assertContains(action, "setMarkStatus(")
        for (file in files) {
            assertFalse(Regex("""status\s*=\s*MarkStatus\.(known|new)""").containsMatchIn(file.readText()), file.name)
        }
    }
}
