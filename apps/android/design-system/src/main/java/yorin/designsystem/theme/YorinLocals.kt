package yorin.designsystem.theme

import androidx.compose.runtime.staticCompositionLocalOf
import yorin.core.capabilities.DeviceCapabilities
import yorin.core.capabilities.InputProfile

val LocalInputProfile = staticCompositionLocalOf { InputProfile.TOUCH }
val LocalDeviceCapabilities = staticCompositionLocalOf { DeviceCapabilities.MobileDefault }
