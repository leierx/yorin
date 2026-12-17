package mihon.feature.yorinserver.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import eu.kanade.presentation.util.Screen
import mihon.app.di.appGraph
import mihon.feature.tv.TvButton
import mihon.feature.tv.TvPanelRow
import mihon.feature.tv.TvSearchField
import mihon.feature.tv.TvTheme
import tachiyomi.i18n.MR
import tachiyomi.presentation.core.components.TvPanelDialog
import tachiyomi.presentation.core.i18n.stringResource
import tachiyomi.presentation.core.theme.IosColors
import tachiyomi.presentation.core.util.LocalIsTv
import tachiyomi.presentation.core.util.tvFocusOnEnter

/**
 * TV: Connect a Yorin server as a dialog. Focus starts on the first server found; "Enter an address" asks for the
 * address and access key with the remote; Back closes (from the entry step, goes back to the list).
 */
@Composable
fun YorinServerTvDialog(onClose: () -> Unit, onOpen: (Screen) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var entering by remember { mutableStateOf(false) }
    var picked by remember { mutableStateOf(false) }
    val model = remember {
        YorinServerConnectModel(context, context.appGraph.yorinServers, scope) { record ->
            onClose()
            onOpen(YorinServerScreen(record.serverId))
        }
    }
    DisposableEffect(model) {
        model.start()
        onDispose(model::stop)
    }
    CompositionLocalProvider(LocalIsTv provides true) {
        TvPanelDialog(onDismissRequest = { if (entering) entering = false else onClose() }) {
            Text(
                stringResource(MR.strings.yorin_server_connect),
                style = MaterialTheme.typography.headlineSmall,
                color = MaterialTheme.colorScheme.onSurface,
            )
            // The TV pages' rows and button need their theme.
            TvTheme {
                Column(
                    Modifier.verticalScroll(rememberScrollState()).padding(top = 16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp),
                ) {
                    if (!entering) {
                        Text(
                            stringResource(MR.strings.yorin_server_tv_about),
                            style = MaterialTheme.typography.bodyLarge,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                        Column(Modifier.tvFocusOnEnter(), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            model.found.forEach { server ->
                                TvPanelRow(
                                    label = server.name,
                                    supporting = foundSubtitle(
                                        server.baseUrl.substringAfter("://").substringBefore(':'),
                                        server.engineLabels,
                                    ),
                                    selected = false,
                                    onClick = {
                                        model.pick(server)
                                        picked = true
                                        entering = true
                                    },
                                )
                            }
                            TvPanelRow(
                                label = stringResource(MR.strings.yorin_server_tv_enter),
                                supporting = stringResource(MR.strings.yorin_server_tv_enter_about),
                                selected = false,
                                onClick = {
                                    picked = false
                                    entering = true
                                },
                            )
                        }
                        Text(
                            stringResource(MR.strings.yorin_server_tv_hint),
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.padding(top = 4.dp),
                        )
                    } else {
                        TvSearchField(
                            query = model.address,
                            onQuery = { model.address = it },
                            onSubmit = { model.address = it },
                            hint = stringResource(MR.strings.yorin_server_address_hint),
                            focusOnOpen = !picked,
                            voice = false,
                            padding = PaddingValues(),
                        )
                        TvSearchField(
                            query = model.key,
                            onQuery = { model.key = it },
                            onSubmit = {
                                model.key = it
                                model.connect()
                            },
                            hint = stringResource(MR.strings.yorin_server_key_hint),
                            focusOnOpen = picked,
                            voice = false,
                            padding = PaddingValues(),
                        )
                        model.error?.let {
                            Text(it, color = IosColors.Red, style = MaterialTheme.typography.bodyMedium)
                        }
                        Spacer(Modifier.height(4.dp))
                        TvButton(
                            label = stringResource(MR.strings.yorin_server_connect_button),
                            icon = null,
                            onClick = model::connect,
                            enabled = !model.busy && model.address.isNotBlank(),
                        )
                    }
                }
            }
        }
    }
}
