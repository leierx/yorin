package yorin.feature.sharedui

import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.ui.unit.dp

fun sourceGridColumns(count: Int): GridCells = if (count == 0) GridCells.Adaptive(128.dp) else GridCells.Fixed(count)
