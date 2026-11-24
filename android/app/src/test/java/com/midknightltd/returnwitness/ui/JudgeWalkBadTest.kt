package com.midknightltd.returnwitness.ui

import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.logic.TestShared
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class JudgeWalkBadTest {
    @get:Rule val rule = createComposeRule()
    private lateinit var walk: JudgeWalk

    @Before fun setUp() {
        TestShared.install()
        walk = JudgeWalk(rule)
    }

    @After fun tearDown() = walk.stop()

    @Test fun offlineTypedNoteAndRenterRefusalNeedAReasonToClose() = with(walk) {
        val note = "Label unreadable in picture"
        val reason = "Renter declined to sign"
        start(online = false, device = DeviceStatus.UNAVAILABLE)
        createKit(listOf(charger))
        openRental()
        see(charger)
        press("capture.type")
        fill("capture.note", note)
        press("capture.confirm")
        sign(staff = true)
        see(S("sign.one_signed"))
        press("common.done")
        press("capture.back_title")
        press("capture.type")
        press("capture.absent")
        press("capture.confirm")
        see(S("pair.title"))
        see(note)
        press("missing.title")
        see(missing)
        press("marks.title")
        press("sign.back")
        sign(staff = true)
        see(S("sign.one_signed"))
        press("common.done")

        press("rental.close")
        see(S("reason.signatures_or_reason_required"))
        fill("rental.close_reason", reason)
        press("rental.close")
        see(S("reason.reason_provided"))
        see(reason)
        see(S("packet.unresolved"))
        see(charger)
        see(missing)
        rule.onNode(button("rental.close")).assertDoesNotExist()
    }
}
