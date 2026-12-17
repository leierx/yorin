package tachiyomi.presentation.core.util

import android.view.KeyEvent
import io.kotest.matchers.shouldBe
import org.junit.jupiter.api.Test

class GamepadKeysTest {

    @Test
    fun `reader map covers shoulders, triggers, X and Y`() {
        GamepadMaps.READER[KeyEvent.KEYCODE_BUTTON_L1] shouldBe KeyEvent.KEYCODE_PAGE_UP
        GamepadMaps.READER[KeyEvent.KEYCODE_BUTTON_R1] shouldBe KeyEvent.KEYCODE_PAGE_DOWN
        GamepadMaps.READER[KeyEvent.KEYCODE_BUTTON_L2] shouldBe KeyEvent.KEYCODE_CHANNEL_DOWN
        GamepadMaps.READER[KeyEvent.KEYCODE_BUTTON_R2] shouldBe KeyEvent.KEYCODE_CHANNEL_UP
        GamepadMaps.READER[KeyEvent.KEYCODE_BUTTON_X] shouldBe KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
        GamepadMaps.READER[KeyEvent.KEYCODE_BUTTON_Y] shouldBe KeyEvent.KEYCODE_MENU
    }

    @Test
    fun `player map covers seek, track skip, play pause and subtitles`() {
        GamepadMaps.PLAYER[KeyEvent.KEYCODE_BUTTON_L1] shouldBe KeyEvent.KEYCODE_MEDIA_REWIND
        GamepadMaps.PLAYER[KeyEvent.KEYCODE_BUTTON_R1] shouldBe KeyEvent.KEYCODE_MEDIA_FAST_FORWARD
        GamepadMaps.PLAYER[KeyEvent.KEYCODE_BUTTON_L2] shouldBe KeyEvent.KEYCODE_MEDIA_PREVIOUS
        GamepadMaps.PLAYER[KeyEvent.KEYCODE_BUTTON_R2] shouldBe KeyEvent.KEYCODE_MEDIA_NEXT
        GamepadMaps.PLAYER[KeyEvent.KEYCODE_BUTTON_X] shouldBe KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
        GamepadMaps.PLAYER[KeyEvent.KEYCODE_BUTTON_Y] shouldBe KeyEvent.KEYCODE_C
    }

    @Test
    fun `one press and release for either order of dual trigger reports`() {
        for (firstAxis in listOf(false, true)) {
            for (releaseAxis in listOf(false, true)) {
                val state = GamepadTriggerState()
                val code = KeyEvent.KEYCODE_BUTTON_L2
                state.changed(1, code, true, firstAxis) shouldBe true
                state.changed(1, code, true, !firstAxis) shouldBe false
                state.changed(1, code, true, firstAxis) shouldBe false
                state.changed(1, code, false, releaseAxis) shouldBe false
                state.changed(1, code, false, !releaseAxis) shouldBe true
                state.changed(1, code, true, firstAxis) shouldBe true
            }
        }
    }

    @Test
    fun `key-only and axis-only devices and left and right triggers act independently`() {
        val state = GamepadTriggerState()
        val left = KeyEvent.KEYCODE_BUTTON_L2
        val right = KeyEvent.KEYCODE_BUTTON_R2
        state.changed(1, left, true, fromAxis = false) shouldBe true
        state.changed(2, left, true, fromAxis = true) shouldBe true
        state.changed(1, right, true, fromAxis = true) shouldBe true
        state.changed(1, left, false, fromAxis = true) shouldBe false
        state.changed(1, left, false, fromAxis = false) shouldBe true
        state.changed(1, right, false, fromAxis = true) shouldBe true
        state.changed(2, left, false, fromAxis = true) shouldBe true
    }

    @Test
    fun `release missed while stopped does not suppress next press`() {
        val state = GamepadTriggerState()
        val left = KeyEvent.KEYCODE_BUTTON_L2
        state.changed(1, left, true, fromAxis = true) shouldBe true
        state.changed(1, left, true, fromAxis = false) shouldBe false
        state.reset()
        state.changed(1, left, true, fromAxis = false) shouldBe true
        state.changed(1, left, false, fromAxis = false) shouldBe true
    }

    @Test
    fun `browse map opens context menu on Y`() {
        GamepadMaps.BROWSE[KeyEvent.KEYCODE_BUTTON_Y] shouldBe KeyEvent.KEYCODE_MENU
    }
}
