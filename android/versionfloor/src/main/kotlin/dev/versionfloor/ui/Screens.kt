package dev.versionfloor.ui

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Dialog
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.os.Build
import android.text.format.DateUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.Window
import android.view.WindowInsetsController
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import dev.versionfloor.Decision
import dev.versionfloor.MaintenanceInfo
import dev.versionfloor.UpdateInfo
import kotlin.math.min

internal enum class ScreenKind { FORCE_UPDATE, MAINTENANCE, SOFT_UPDATE }

private const val MIN_TARGET_DP = 48
private const val MAX_CONTENT_DP = 480
private const val SOFT_MAX_DP = 400
private const val SCRIM_DIM = 0.54f

private fun Context.dp(value: Int): Int =
    TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value.toFloat(), resources.displayMetrics).toInt()

/** A column that never grows wider than [maxWidth]. */
@SuppressLint("ViewConstructor")
private class CappedColumn(context: Context, private val maxWidth: Int) : LinearLayout(context) {
    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val size = MeasureSpec.getSize(widthMeasureSpec)
        val capped = if (MeasureSpec.getMode(widthMeasureSpec) != MeasureSpec.UNSPECIFIED && size > maxWidth) {
            MeasureSpec.makeMeasureSpec(maxWidth, MeasureSpec.EXACTLY)
        } else {
            widthMeasureSpec
        }
        super.onMeasure(capped, heightMeasureSpec)
    }
}

/** Builds the dialog of one state; a custom [factory] supplies the content view instead of the default. */
internal fun buildDialog(
    activity: Activity,
    kind: ScreenKind,
    decision: Decision,
    ui: VersionFloorUi,
    actions: VersionFloorActions,
    report: (Throwable) -> Unit,
): Dialog {
    val theme = ui.theme.resolve(activity)
    val factory = when (kind) {
        ScreenKind.FORCE_UPDATE -> ui.forceUpdateFactory
        ScreenKind.MAINTENANCE -> ui.maintenanceFactory
        ScreenKind.SOFT_UPDATE -> ui.softUpdateFactory
    }
    val custom = factory?.let {
        try {
            it.create(activity, decision, actions)
        } catch (e: Exception) {
            report(e)
            null
        }
    }
    val title = (if (kind == ScreenKind.MAINTENANCE) decision.maintenance?.title else decision.update?.title).orEmpty()
    return if (kind == ScreenKind.SOFT_UPDATE) {
        softDialog(activity, theme, title, custom, decision.update, actions)
    } else {
        val content = custom ?: if (kind == ScreenKind.FORCE_UPDATE) {
            forceContent(activity, theme, decision.update, actions)
        } else {
            maintenanceContent(activity, theme, decision.maintenance, actions)
        }
        fullScreenDialog(activity, theme, title, content)
    }
}

private fun fullScreenDialog(activity: Activity, theme: ResolvedVersionFloorTheme, title: String, content: View): Dialog {
    val dialog = Dialog(activity, android.R.style.Theme_Material_NoActionBar)
    dialog.requestWindowFeature(Window.FEATURE_NO_TITLE)
    dialog.setContentView(content)
    dialog.setTitle(title)
    dialog.setCancelable(false)
    dialog.setCanceledOnTouchOutside(false)
    dialog.setOnKeyListener { _, keyCode, _ -> keyCode == KeyEvent.KEYCODE_BACK }
    dialog.window?.apply {
        setLayout(MATCH_PARENT, MATCH_PARENT)
        setBackgroundDrawable(ColorDrawable(theme.backgroundColor))
        @Suppress("DEPRECATION")
        statusBarColor = theme.backgroundColor
        @Suppress("DEPRECATION")
        navigationBarColor = theme.backgroundColor
        if (Build.VERSION.SDK_INT >= 30) {
            val light = isLightColor(theme.backgroundColor)
            val bars = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            insetsController?.setSystemBarsAppearance(if (light) bars else 0, bars)
        }
    }
    return dialog
}

private fun softDialog(
    activity: Activity,
    theme: ResolvedVersionFloorTheme,
    title: String,
    custom: View?,
    update: UpdateInfo?,
    actions: VersionFloorActions,
): Dialog {
    val dialog = Dialog(activity)
    dialog.requestWindowFeature(Window.FEATURE_NO_TITLE)
    val content = custom ?: softContent(activity, theme, update, actions) { dialog.cancel() }
    dialog.setContentView(content)
    dialog.setTitle(title)
    dialog.setCancelable(true)
    dialog.setCanceledOnTouchOutside(true)
    dialog.setOnCancelListener { actions.dismissSoftUpdate() }
    dialog.window?.apply {
        if (custom == null) {
            val card = GradientDrawable().apply {
                setColor(theme.backgroundColor)
                cornerRadius = activity.dp(16).toFloat()
            }
            setBackgroundDrawable(card)
            val width = min(activity.resources.displayMetrics.widthPixels - activity.dp(48), activity.dp(SOFT_MAX_DP))
            setLayout(width, WRAP_CONTENT)
        } else {
            setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
            setLayout(WRAP_CONTENT, WRAP_CONTENT)
        }
        setDimAmount(SCRIM_DIM)
    }
    return dialog
}

private fun forceContent(activity: Activity, theme: ResolvedVersionFloorTheme, update: UpdateInfo?, actions: VersionFloorActions): View {
    if (update == null) return View(activity)
    val column = columnOf(activity)
    logo(activity, theme, 24)?.let(column::addView)
    column.addView(titleView(activity, theme, update.title, center = true))
    column.addView(messageView(activity, theme, update.message, center = true, top = 16))
    val url = TextView(activity).apply {
        text = update.storeUrl
        contentDescription = update.storeUrl
        setTextColor(theme.textColor)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
        textAlignment = View.TEXT_ALIGNMENT_CENTER
        setTextIsSelectable(true)
        visibility = View.GONE
    }
    val button = button(activity, theme, update.primaryLabel ?: update.title, primary = true) {
        val opened = try {
            actions.openStore()
        } catch (_: Exception) {
            false
        }
        url.visibility = if (opened) View.GONE else View.VISIBLE
    }
    column.addView(button, rowParams(activity, top = 32))
    column.addView(url, rowParams(activity, top = 16))
    return frame(activity, theme, column, update.title)
}

private fun maintenanceContent(activity: Activity, theme: ResolvedVersionFloorTheme, info: MaintenanceInfo?, actions: VersionFloorActions): View {
    if (info == null) return View(activity)
    val column = columnOf(activity)
    logo(activity, theme, 24)?.let(column::addView)
    column.addView(titleView(activity, theme, info.title, center = true))
    column.addView(messageView(activity, theme, info.message, center = true, top = 16))
    info.endsAt?.let { endsAt ->
        val text = formatEnd(activity, endsAt)
        val end = messageView(activity, theme, text, center = true, top = 16)
        end.contentDescription = text
        column.addView(end)
    }
    info.link?.let { link ->
        column.addView(button(activity, theme, link.label, primary = true) { actions.openMaintenanceLink() }, rowParams(activity, top = 32))
    }
    return frame(activity, theme, column, info.title)
}

private fun softContent(
    activity: Activity,
    theme: ResolvedVersionFloorTheme,
    update: UpdateInfo?,
    actions: VersionFloorActions,
    onSecondary: () -> Unit,
): View {
    if (update == null) return View(activity)
    val column = LinearLayout(activity).apply {
        orientation = LinearLayout.VERTICAL
        setPaddingRelative(activity.dp(24), activity.dp(24), activity.dp(24), activity.dp(24))
    }
    logo(activity, theme, 16)?.let(column::addView)
    column.addView(titleView(activity, theme, update.title, center = false))
    column.addView(messageView(activity, theme, update.message, center = false, top = 12))
    column.addView(button(activity, theme, update.primaryLabel ?: update.title, primary = true) { actions.openStore() }, rowParams(activity, top = 24))
    update.secondaryLabel?.let { label ->
        column.addView(button(activity, theme, label, primary = false) { onSecondary() }, rowParams(activity, top = 8))
    }
    val scroll = ScrollView(activity)
    scroll.addView(column, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
    if (Build.VERSION.SDK_INT >= 28) scroll.accessibilityPaneTitle = update.title
    return scroll
}

private fun columnOf(activity: Activity): LinearLayout = CappedColumn(activity, activity.dp(MAX_CONTENT_DP)).apply {
    orientation = LinearLayout.VERTICAL
    setPaddingRelative(activity.dp(24), activity.dp(24), activity.dp(24), activity.dp(24))
}

private fun frame(activity: Activity, theme: ResolvedVersionFloorTheme, column: View, title: String): View {
    val holder = FrameLayout(activity)
    holder.addView(column, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.CENTER))
    val scroll = ScrollView(activity).apply {
        isFillViewport = true
        fitsSystemWindows = true
        setBackgroundColor(theme.backgroundColor)
        if (Build.VERSION.SDK_INT >= 28) accessibilityPaneTitle = title
    }
    scroll.addView(holder, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
    return scroll
}

private fun rowParams(activity: Activity, top: Int) =
    LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = activity.dp(top) }

private fun logo(activity: Activity, theme: ResolvedVersionFloorTheme, bottom: Int): View? {
    val drawable = theme.logo ?: return null
    val image = ImageView(activity).apply {
        setImageDrawable(drawable.constantState?.newDrawable(activity.resources)?.mutate() ?: drawable)
        adjustViewBounds = true
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
    }
    return FrameLayout(activity).apply {
        addView(image, FrameLayout.LayoutParams(WRAP_CONTENT, WRAP_CONTENT, Gravity.CENTER_HORIZONTAL))
        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { bottomMargin = activity.dp(bottom) }
    }
}

private fun titleView(activity: Activity, theme: ResolvedVersionFloorTheme, text: String, center: Boolean): TextView =
    TextView(activity).apply {
        this.text = text
        setTextColor(theme.textColor)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 24f)
        textAlignment = if (center) View.TEXT_ALIGNMENT_CENTER else View.TEXT_ALIGNMENT_VIEW_START
        if (Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true
    }

private fun messageView(activity: Activity, theme: ResolvedVersionFloorTheme, text: String, center: Boolean, top: Int): TextView =
    TextView(activity).apply {
        this.text = text
        setTextColor(theme.textColor)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
        textAlignment = if (center) View.TEXT_ALIGNMENT_CENTER else View.TEXT_ALIGNMENT_VIEW_START
        layoutParams = LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = activity.dp(top) }
    }

private fun button(activity: Activity, theme: ResolvedVersionFloorTheme, label: String, primary: Boolean, onClick: () -> Unit): Button =
    Button(activity).apply {
        text = label
        isAllCaps = false
        minHeight = activity.dp(MIN_TARGET_DP)
        minimumHeight = activity.dp(MIN_TARGET_DP)
        minWidth = activity.dp(MIN_TARGET_DP)
        minimumWidth = activity.dp(MIN_TARGET_DP)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 14f)
        stateListAnimator = null
        setPaddingRelative(activity.dp(24), activity.dp(12), activity.dp(24), activity.dp(12))
        val ink = if (primary) theme.onAccentColor else theme.accentColor
        setTextColor(ink)
        val shape = GradientDrawable().apply {
            cornerRadius = activity.dp(20).toFloat()
            setColor(if (primary) theme.accentColor else Color.TRANSPARENT)
        }
        background = RippleDrawable(ColorStateList.valueOf((ink and 0x00FFFFFF) or 0x33000000), shape, null)
        setOnClickListener { onClick() }
    }

/** Date and time in the device locale and time zone, with no added words. */
internal fun formatEnd(context: Context, endsAtMillis: Long): String = DateUtils.formatDateTime(
    context,
    endsAtMillis,
    DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_NUMERIC_DATE or DateUtils.FORMAT_SHOW_YEAR or DateUtils.FORMAT_SHOW_TIME,
)
