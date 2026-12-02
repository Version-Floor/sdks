package dev.versionfloor.compose

import android.annotation.SuppressLint
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.text.format.DateUtils
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import dev.versionfloor.MaintenanceInfo
import dev.versionfloor.UpdateInfo
import dev.versionfloor.ui.ResolvedVersionFloorTheme
import dev.versionfloor.ui.VersionFloorActions

private val MinTarget = 48.dp
private val SoftMax = 400.dp

@Composable
internal fun ForceUpdateScreen(update: UpdateInfo, actions: VersionFloorActions, theme: ResolvedVersionFloorTheme) {
    var failed by remember { mutableStateOf(false) }
    BlockingCard(theme, update.title) {
        DialogBody(update.title, update.message, theme, theme.logo)
        Spacer(Modifier.padding(top = 24.dp))
        VfButton(update.primaryLabel ?: update.title, theme, primary = true) {
            failed = !(try {
                actions.openStore()
            } catch (_: Exception) {
                false
            })
        }
        if (failed) {
            Spacer(Modifier.padding(top = 16.dp))
            SelectionContainer {
                BasicText(
                    update.storeUrl,
                    modifier = Modifier.fillMaxWidth().semantics { contentDescription = update.storeUrl },
                    style = bodyStyle(theme, TextAlign.Start),
                )
            }
        }
    }
}

@Composable
internal fun MaintenanceScreen(info: MaintenanceInfo, actions: VersionFloorActions, theme: ResolvedVersionFloorTheme) {
    val context = LocalContext.current
    BlockingCard(theme, info.title) {
        DialogBody(info.title, info.message, theme, theme.logo)
        info.endsAt?.let { endsAt ->
            val text = remember(endsAt) { formatEnd(context, endsAt) }
            Spacer(Modifier.padding(top = 12.dp))
            BasicText(
                text,
                modifier = Modifier.fillMaxWidth().semantics { contentDescription = text },
                style = bodyStyle(theme, TextAlign.Start),
            )
        }
        info.link?.let { link ->
            Spacer(Modifier.padding(top = 24.dp))
            VfButton(link.label, theme, primary = true) { actions.openMaintenanceLink() }
        }
    }
}

/** Scrim and card; back acts as the secondary button, a tap on the scrim does nothing. */
@Composable
internal fun SoftUpdateScreen(update: UpdateInfo, actions: VersionFloorActions, theme: ResolvedVersionFloorTheme) {
    SoftScrim {
        DialogCard(theme, update.title) {
            DialogBody(update.title, update.message, theme, theme.logo)
            Spacer(Modifier.padding(top = 24.dp))
            VfButton(update.primaryLabel ?: update.title, theme, primary = true) { actions.openStore() }
            update.secondaryLabel?.let { label ->
                Spacer(Modifier.padding(top = 8.dp))
                VfButton(label, theme, primary = false) { actions.dismissSoftUpdate() }
            }
        }
    }
}

/** Dimmed full-window layer that centers [content]; taps on it do nothing. */
@Composable
internal fun SoftScrim(content: @Composable () -> Unit) {
    Scrim(content)
}

/** Force update and maintenance card: the scrim takes taps and does nothing with them. */
@Composable
internal fun BlockingCard(theme: ResolvedVersionFloorTheme, title: String, content: @Composable ColumnScope.() -> Unit) {
    Scrim { DialogCard(theme, title, content) }
}

@Composable
private fun Scrim(content: @Composable () -> Unit) {
    Box(Modifier.fillMaxSize().testTag(SCRIM_TAG).background(Color(SCRIM))) {
        // Sibling below the card: it gets touches outside the card only, so the card keeps scrolling.
        Box(Modifier.fillMaxSize().absorbGestures())
        Box(Modifier.fillMaxSize().safeDrawingPadding(), contentAlignment = Alignment.Center) { content() }
    }
}

/** Swallows taps and drags without click semantics or a focus target. */
internal fun Modifier.absorbGestures(): Modifier = pointerInput(Unit) {
    awaitEachGesture {
        awaitFirstDown(requireUnconsumed = false).consume()
        do {
            val event = awaitPointerEvent()
            event.changes.forEach { it.consume() }
        } while (event.changes.any { it.pressed })
    }
}

/** Swallows taps only, so the card's own scroll still gets drags. */
private fun Modifier.absorbTaps(): Modifier = pointerInput(Unit) { detectTapGestures { } }

/** The card shared by the three screens; it scrolls when text or font scale make it tall. */
@Composable
private fun DialogCard(theme: ResolvedVersionFloorTheme, title: String, content: @Composable ColumnScope.() -> Unit) {
    val shape = RoundedCornerShape(16.dp)
    Column(
        Modifier
            .padding(24.dp)
            .widthIn(max = SoftMax)
            .shadow(6.dp, shape)
            .clip(shape)
            .background(Color(theme.backgroundColor))
            .absorbTaps()
            .semantics { paneTitle = title }
            .verticalScroll(rememberScrollState())
            .padding(24.dp),
        content = content,
    )
}

@Composable
private fun ColumnScope.DialogBody(title: String, message: String, theme: ResolvedVersionFloorTheme, logo: Drawable?) {
    logo?.let { LogoImage(it, 16) }
    BasicText(title, Modifier.semantics { heading() }, titleStyle(theme, TextAlign.Start))
    Spacer(Modifier.padding(top = 12.dp))
    BasicText(message, style = bodyStyle(theme, TextAlign.Start))
}

@Composable
internal fun VfButton(label: String, theme: ResolvedVersionFloorTheme, primary: Boolean, onClick: () -> Unit) {
    val ink = Color(if (primary) theme.onAccentColor else theme.accentColor)
    Box(
        Modifier
            .fillMaxWidth()
            .heightIn(min = MinTarget)
            .clip(RoundedCornerShape(20.dp))
            .background(if (primary) Color(theme.accentColor) else Color.Transparent)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 24.dp, vertical = 12.dp),
        contentAlignment = Alignment.Center,
    ) {
        BasicText(label, style = TextStyle(color = ink, fontSize = 14.sp, textAlign = TextAlign.Center))
    }
}

@Composable
private fun LogoImage(drawable: Drawable, bottom: Int) {
    val bitmap = remember(drawable) { drawable.toImageBitmap() }
    Box(Modifier.fillMaxWidth().padding(bottom = bottom.dp), contentAlignment = Alignment.Center) {
        Image(bitmap, contentDescription = null)
    }
}

@SuppressLint("UseKtx")
private fun Drawable.toImageBitmap(): androidx.compose.ui.graphics.ImageBitmap {
    val copy = constantState?.newDrawable()?.mutate() ?: this
    val width = copy.intrinsicWidth.takeIf { it > 0 } ?: 96
    val height = copy.intrinsicHeight.takeIf { it > 0 } ?: 96
    val bitmap = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
    copy.setBounds(0, 0, width, height)
    copy.draw(Canvas(bitmap))
    return bitmap.asImageBitmap()
}

private fun titleStyle(theme: ResolvedVersionFloorTheme, align: TextAlign) =
    TextStyle(color = Color(theme.textColor), fontSize = 24.sp, textAlign = align)

private fun bodyStyle(theme: ResolvedVersionFloorTheme, align: TextAlign) =
    TextStyle(color = Color(theme.textColor), fontSize = 16.sp, textAlign = align)

/** Date and time in the device locale and time zone, with no added words. */
internal fun formatEnd(context: android.content.Context, endsAtMillis: Long): String = DateUtils.formatDateTime(
    context,
    endsAtMillis,
    DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_NUMERIC_DATE or DateUtils.FORMAT_SHOW_YEAR or DateUtils.FORMAT_SHOW_TIME,
)

internal const val SCRIM: Long = 0x8A000000

/** Test tag of the dimmed layer behind the default cards. */
internal const val SCRIM_TAG: String = "vf_scrim"
