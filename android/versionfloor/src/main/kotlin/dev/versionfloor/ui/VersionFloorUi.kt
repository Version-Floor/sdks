package dev.versionfloor.ui

import android.app.Activity
import android.content.Context
import android.graphics.Color
import android.graphics.drawable.Drawable
import android.util.TypedValue
import android.view.View
import dev.versionfloor.Decision
import dev.versionfloor.VersionFloor

/** What a screen can do. Each call returns without throwing. */
public interface VersionFloorActions {
    /** False when the store could not be opened. */
    public fun openStore(): Boolean

    /** Hides the soft update and remembers the dismissal. */
    public fun dismissSoftUpdate()

    /** False when the link could not be opened. */
    public fun openMaintenanceLink(): Boolean
}

/** The actions of [VersionFloor]. */
public object DefaultVersionFloorActions : VersionFloorActions {
    override fun openStore(): Boolean = VersionFloor.openStore()

    override fun dismissSoftUpdate(): Unit = VersionFloor.dismissSoftUpdate()

    override fun openMaintenanceLink(): Boolean = VersionFloor.openMaintenanceLink()
}

/** Builds the view of one state in place of the default. */
public fun interface VersionFloorViewFactory {
    public fun create(activity: Activity, decision: Decision, actions: VersionFloorActions): View
}

/** Look of the default screens. Every value left null follows the host activity theme. */
public class VersionFloorTheme @JvmOverloads constructor(
    /** Shown above the title of every default screen. */
    public val logo: Drawable? = null,
    public val backgroundColor: Int? = null,
    public val textColor: Int? = null,
    public val accentColor: Int? = null,
    public val onAccentColor: Int? = null,
) {
    /** Fills every unset value from the theme of [context]. */
    public fun resolve(context: Context): ResolvedVersionFloorTheme {
        val background = opaque(backgroundColor ?: attrColor(context, android.R.attr.colorBackground) ?: Color.WHITE)
        val text = textColor ?: attrColor(context, android.R.attr.textColorPrimary)
            ?: if (isLightColor(background)) Color.BLACK else Color.WHITE
        val accent = accentColor ?: listOfNotNull(
            attrColor(context, android.R.attr.colorPrimary),
            attrColor(context, android.R.attr.colorAccent),
        ).firstOrNull { contrast(it, background) >= MIN_ACCENT_CONTRAST } ?: FALLBACK_ACCENT.takeIf { contrast(it, background) >= MIN_ACCENT_CONTRAST } ?: text
        val onAccent = onAccentColor ?: if (isLightColor(accent)) Color.BLACK else Color.WHITE
        return ResolvedVersionFloorTheme(logo, background, text, accent, onAccent)
    }
}

/** A [VersionFloorTheme] with every color filled in. */
public class ResolvedVersionFloorTheme internal constructor(
    public val logo: Drawable?,
    public val backgroundColor: Int,
    public val textColor: Int,
    public val accentColor: Int,
    public val onAccentColor: Int,
)

/** Customization of the default UI: a theme and one optional view factory per state. */
public class VersionFloorUi private constructor(builder: Builder) {
    public constructor() : this(Builder())

    public val theme: VersionFloorTheme = builder.theme
    public val forceUpdateFactory: VersionFloorViewFactory? = builder.forceUpdate
    public val softUpdateFactory: VersionFloorViewFactory? = builder.softUpdate
    public val maintenanceFactory: VersionFloorViewFactory? = builder.maintenance

    public class Builder {
        internal var theme: VersionFloorTheme = VersionFloorTheme()
        internal var forceUpdate: VersionFloorViewFactory? = null
        internal var softUpdate: VersionFloorViewFactory? = null
        internal var maintenance: VersionFloorViewFactory? = null

        public fun theme(value: VersionFloorTheme): Builder = apply { theme = value }

        public fun forceUpdate(value: VersionFloorViewFactory?): Builder = apply { forceUpdate = value }

        public fun softUpdate(value: VersionFloorViewFactory?): Builder = apply { softUpdate = value }

        public fun maintenance(value: VersionFloorViewFactory?): Builder = apply { maintenance = value }

        public fun build(): VersionFloorUi = VersionFloorUi(this)
    }
}

private const val MIN_ACCENT_CONTRAST: Double = 3.0

private const val FALLBACK_ACCENT: Int = 0xFF1A73E8.toInt()

private fun opaque(color: Int): Int = color or 0xFF000000.toInt()

/** True when black text reads better than white on [color]. */
internal fun isLightColor(color: Int): Boolean = luminance(color) > 0.179

private fun luminance(color: Int): Double {
    fun channel(value: Int): Double {
        val c = value / 255.0
        return if (c <= 0.03928) c / 12.92 else Math.pow((c + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * channel(Color.red(color)) + 0.7152 * channel(Color.green(color)) + 0.0722 * channel(Color.blue(color))
}

/** WCAG contrast ratio of two opaque colors. */
private fun contrast(a: Int, b: Int): Double {
    val la = luminance(a)
    val lb = luminance(b)
    return (maxOf(la, lb) + 0.05) / (minOf(la, lb) + 0.05)
}

private fun attrColor(context: Context, attr: Int): Int? {
    val value = TypedValue()
    if (!context.theme.resolveAttribute(attr, value, true)) return null
    if (value.type in TypedValue.TYPE_FIRST_COLOR_INT..TypedValue.TYPE_LAST_COLOR_INT) return value.data
    if (value.resourceId == 0) return null
    return try {
        context.getColorStateList(value.resourceId).defaultColor
    } catch (_: Exception) {
        null
    }
}
