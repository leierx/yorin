package yorin.feature.sharedui

import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import mihon.icons.materialsymbols.MaterialSymbols
import mihon.icons.materialsymbols.automirroredrounded.ArrowBack
import tachiyomi.i18n.MR
import tachiyomi.presentation.core.i18n.stringResource
import yorin.designsystem.components.YorinIconButton
import yorin.designsystem.components.YorinRow
import yorin.designsystem.components.YorinScaffold
import yorin.designsystem.components.YorinSelect
import yorin.designsystem.components.YorinTextField
import yorin.designsystem.theme.LocalDeviceCapabilities
import yorin.feature.vm.PreferenceSpec

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SharedUtilityScaffold(
    title: String,
    onBack: (() -> Unit)? = null,
    actions: @Composable RowScope.() -> Unit = {},
    content: @Composable (PaddingValues) -> Unit,
) {
    val isDpad = LocalDeviceCapabilities.current.isDpad
    YorinScaffold(
        topBar = {
            TopAppBar(
                title = { Text(title) },
                windowInsets = if (isDpad) WindowInsets(0) else TopAppBarDefaults.windowInsets,
                navigationIcon = {
                    if (onBack != null) {
                        YorinIconButton(onClick = onBack) {
                            Icon(
                                MaterialSymbols.AutoMirroredRounded.ArrowBack,
                                contentDescription = stringResource(MR.strings.action_bar_up_description),
                            )
                        }
                    }
                },
                actions = actions,
            )
        },
        content = content,
    )
}

// Actions and toggles emit the key; edits append '=' and the selected index or raw text.
@Composable
fun PreferenceSpecList(
    specs: List<PreferenceSpec>,
    onAction: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    LazyColumn(modifier) {
        items(specs.filter { it.visible }, key = { it.key }) { spec ->
            when (spec) {
                is PreferenceSpec.Action -> YorinRow(
                    title = spec.title,
                    subtitle = spec.subtitle,
                    focusKey = spec.key,
                    onClick = { onAction(spec.key) },
                )
                is PreferenceSpec.Toggle -> YorinRow(
                    title = spec.title,
                    subtitle = spec.subtitle,
                    focusKey = spec.key,
                    onClick = { onAction(spec.key) },
                    trailing = { Switch(checked = spec.checked, onCheckedChange = null) },
                )
                is PreferenceSpec.Select -> {
                    YorinSelect(
                        label = spec.title,
                        options = spec.options,
                        selectedIndex = spec.selectedIndex,
                        onSelect = { onAction("${spec.key}=$it") },
                    )
                    spec.subtitle?.let { Text(it) }
                }
                is PreferenceSpec.Text -> YorinTextField(
                    value = spec.value,
                    onValueChange = { onAction("${spec.key}=$it") },
                    modifier = Modifier.fillMaxWidth(),
                    label = spec.title,
                    supportingText = spec.subtitle?.let { { Text(it) } },
                )
            }
        }
    }
}
