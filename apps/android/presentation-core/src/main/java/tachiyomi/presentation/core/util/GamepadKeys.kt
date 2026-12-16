package tachiyomi.presentation.core.util

import android.view.InputDevice
import android.view.KeyEvent
import android.view.MotionEvent

/** Maps controller buttons to existing remote/keyboard keycodes so gamepads work across reader, player and lists. */
object GamepadMaps {

    val READER: Map<Int, Int> = mapOf(
        KeyEvent.KEYCODE_BUTTON_L1 to KeyEvent.KEYCODE_PAGE_UP,
        KeyEvent.KEYCODE_BUTTON_R1 to KeyEvent.KEYCODE_PAGE_DOWN,
        KeyEvent.KEYCODE_BUTTON_L2 to KeyEvent.KEYCODE_CHANNEL_DOWN,
        KeyEvent.KEYCODE_BUTTON_R2 to KeyEvent.KEYCODE_CHANNEL_UP,
        KeyEvent.KEYCODE_BUTTON_X to KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
        KeyEvent.KEYCODE_BUTTON_Y to KeyEvent.KEYCODE_MENU,
    )

    val PLAYER: Map<Int, Int> = mapOf(
        KeyEvent.KEYCODE_BUTTON_L1 to KeyEvent.KEYCODE_MEDIA_REWIND,
        KeyEvent.KEYCODE_BUTTON_R1 to KeyEvent.KEYCODE_MEDIA_FAST_FORWARD,
        KeyEvent.KEYCODE_BUTTON_L2 to KeyEvent.KEYCODE_MEDIA_PREVIOUS,
        KeyEvent.KEYCODE_BUTTON_R2 to KeyEvent.KEYCODE_MEDIA_NEXT,
        KeyEvent.KEYCODE_BUTTON_X to KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE,
        KeyEvent.KEYCODE_BUTTON_Y to KeyEvent.KEYCODE_C,
    )

    val BROWSE: Map<Int, Int> = mapOf(
        KeyEvent.KEYCODE_BUTTON_Y to KeyEvent.KEYCODE_MENU,
    )
}

/** Returns a copy of this event with its keycode remapped via [table], or null if untouched. */
fun KeyEvent.remapGamepad(table: Map<Int, Int>): KeyEvent? {
    if (!KeyEvent.isGamepadButton(keyCode)) return null
    val mapped = table[keyCode] ?: return null
    return KeyEvent(
        downTime,
        eventTime,
        action,
        mapped,
        repeatCount,
        metaState,
        deviceId,
        scanCode,
        flags,
        source,
    )
}

/** A trigger reported by both a key and an axis stays down until both are released. */
class GamepadTriggerState {
    private val axes = mutableSetOf<Pair<Int, Int>>()
    private val keys = mutableSetOf<Pair<Int, Int>>()

    fun reset() {
        axes.clear()
        keys.clear()
    }

    fun changed(deviceId: Int, code: Int, down: Boolean, fromAxis: Boolean): Boolean {
        val trigger = deviceId to code
        val reports = if (fromAxis) axes else keys
        val other = if (fromAxis) keys else axes
        val changed = if (down) reports.add(trigger) else reports.remove(trigger)
        return changed && trigger !in other
    }
}

class GamepadTriggerMapper(private val threshold: Float = 0.5f) {
    private val state = GamepadTriggerState()

    fun reset() = state.reset()

    fun consumeDuplicateKey(event: KeyEvent): Boolean {
        if (event.keyCode != KeyEvent.KEYCODE_BUTTON_L2 && event.keyCode != KeyEvent.KEYCODE_BUTTON_R2) return false
        if (event.action != KeyEvent.ACTION_DOWN && event.action != KeyEvent.ACTION_UP) return false
        return !state.changed(event.deviceId, event.keyCode, event.action == KeyEvent.ACTION_DOWN, fromAxis = false)
    }

    fun onMotion(event: MotionEvent, table: Map<Int, Int>, dispatch: (KeyEvent) -> Boolean): Boolean {
        if (event.source and InputDevice.SOURCE_JOYSTICK != InputDevice.SOURCE_JOYSTICK) return false
        if (event.action != MotionEvent.ACTION_MOVE) return false
        val l = maxOf(
            event.getAxisValue(MotionEvent.AXIS_LTRIGGER),
            event.getAxisValue(MotionEvent.AXIS_BRAKE),
        ) >= threshold
        val r = maxOf(
            event.getAxisValue(MotionEvent.AXIS_RTRIGGER),
            event.getAxisValue(MotionEvent.AXIS_GAS),
        ) >= threshold
        fun edge(code: Int, down: Boolean): Boolean {
            val mapped = table[code] ?: return false
            if (!state.changed(event.deviceId, code, down, fromAxis = true)) return false
            return dispatch(triggerEvent(event.eventTime, event.deviceId, down, mapped))
        }
        val leftHandled = edge(KeyEvent.KEYCODE_BUTTON_L2, l)
        return edge(KeyEvent.KEYCODE_BUTTON_R2, r) || leftHandled
    }

    private fun triggerEvent(time: Long, deviceId: Int, down: Boolean, code: Int) = KeyEvent(
        time,
        time,
        if (down) KeyEvent.ACTION_DOWN else KeyEvent.ACTION_UP,
        code,
        0,
        0,
        deviceId,
        0,
        0,
        InputDevice.SOURCE_GAMEPAD,
    )
}
