package io.github.novapizza.licham.widget

import androidx.compose.ui.graphics.luminance
import android.app.WallpaperManager
import android.app.WallpaperColors
import android.os.Build
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.provider.Settings
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.update
import androidx.compose.runtime.remember
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.sp
import androidx.glance.LocalContext
import androidx.glance.appwidget.updateAll
import androidx.glance.unit.ColorProvider
import io.github.novapizza.licham.AppState
import io.github.novapizza.licham.MainActivity
import io.github.novapizza.licham.Tab
import io.github.novapizza.licham.ThemePref
import io.github.novapizza.licham.core.SolarDate
import io.github.novapizza.licham.ui.LichAmColors
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.ZoneId
import androidx.glance.color.ColorProvider as DayNightColor

/**
 * The app's colours for a widget: the palette chosen in the app (element / accent), light and
 * dark from shared/design/tokens.json. "Theo hệ thống" follows the launcher's day/night; a theme
 * forced in the app is kept.
 */
internal class WidgetLook(private val light: LichAmColors, private val dark: LichAmColors, private val theme: ThemePref) {
    /** The colours in use now, for what is drawn on a bitmap (no day/night switch there). */
    fun now(context: Context): LichAmColors = when (theme) {
        ThemePref.LIGHT -> light
        ThemePref.DARK -> dark
        ThemePref.SYSTEM -> {
            val night = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
            if (night) dark else light
        }
    }

    fun color(pick: (LichAmColors) -> Color): ColorProvider = when (theme) {
        ThemePref.SYSTEM -> DayNightColor(day = pick(light), night = pick(dark))
        ThemePref.LIGHT -> ColorProvider(pick(light))
        ThemePref.DARK -> ColorProvider(pick(dark))
    }

    companion object {
        fun of(context: Context): WidgetLook {
            val app = AppState(context.applicationContext)
            return WidgetLook(LichAmColors.of(app.palette, false), LichAmColors.of(app.palette, true), app.themePref)
        }

        /**
         * Colours for a widget with no card, on the wallpaper: the light palette (dark text) when the
         * wallpaper suits dark text, as the launcher decides for its own labels, else the dark palette
         * (light text). Read at each redraw: a new wallpaper shows at the next update (hourly, at
         * midnight, or when the app opens), as no broadcast tells an app it changed.
         */
        fun onWallpaper(context: Context): WidgetLook {
            val app = AppState(context.applicationContext)
            val colors = LichAmColors.of(app.palette, dark = !wallpaperSuitsDarkText(context))
            return WidgetLook(colors, colors, ThemePref.LIGHT)
        }

        /**
         * Colours for a widget on a card of [bg] (a colour picked in the app): the dark palette
         * (light text) on a dark colour, else the light one. 0.18 is about where white and black
         * text have the same contrast on it.
         */
        fun onColor(context: Context, bg: Color): WidgetLook {
            val app = AppState(context.applicationContext)
            val colors = LichAmColors.of(app.palette, dark = bg.luminance() < 0.18f)
            return WidgetLook(colors, colors, ThemePref.LIGHT)
        }

        /**
         * Android 12+: the wallpaper's HINT_SUPPORTS_DARK_TEXT; 8.1-11: its main colour is light;
         * older, or no colours: false (light text, most wallpapers being darker).
         */
        private fun wallpaperSuitsDarkText(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O_MR1) return false
            val colors = runCatching { WallpaperManager.getInstance(context).getWallpaperColors(WallpaperManager.FLAG_SYSTEM) }.getOrNull() ?: return false
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                colors.colorHints and WallpaperColors.HINT_SUPPORTS_DARK_TEXT != 0
            } else {
                Color(colors.primaryColor.toArgb()).luminance() > 0.5f
            }
        }
    }
}

/** Font size in sp that stays [dp] dp whatever the phone's font scale: widget text is sized to its box. */
@Composable
internal fun fixedSp(dp: Float): TextUnit = (dp / LocalWidgetFontScale.current).sp

/** The font scale [fixedSp] divides by; set at each widget's root by [WidgetFontScale.Provide]. */
internal val LocalWidgetFontScale = compositionLocalOf { 1f }

/**
 * The phone's font scale for the widgets, read from the setting (not the process's configuration,
 * which a process woken by [FontScaleJob] might not have updated yet) and held as state, so a new
 * value also recomposes Glance sessions still running. Not shown to be needed: font size changes
 * a few seconds apart were redrawn late on the emulator (2026-11-24), but JobScheduler had stopped
 * the app's jobs then (WITHIN_QUOTA: at most 20 jobs a minute, and every widget update is a
 * WorkManager job per widget), which explains the delay on its own.
 */
internal object WidgetFontScale {
    private val scale = MutableStateFlow<Float?>(null)

    /** Reads the setting again (before the widgets are redrawn). */
    fun sync(context: Context) {
        scale.value = runCatching { Settings.System.getFloat(context.contentResolver, Settings.System.FONT_SCALE) }
            .getOrElse { context.resources.configuration.fontScale }
    }

    /** [content] with [LocalWidgetFontScale] following the setting. */
    @Composable
    fun Provide(content: @Composable () -> Unit) {
        val context = LocalContext.current
        if (scale.value == null) sync(context)
        val value by scale.collectAsState()
        CompositionLocalProvider(LocalWidgetFontScale provides (value ?: 1f), content = content)
    }
}

internal fun Float.clampTo(min: Float, max: Float) = coerceIn(min, max)

/**
 * What a widget reads from the app's settings (background, palette, theme, events), read again in a
 * Glance session that is still running. Glance keeps a widget's session open a while after each
 * update, and what provideGlance read before provideContent stays as it was in it: a new background
 * picked in the app did not show (emulator, 2026-11-29: prefs said COLOR, the widget kept the
 * theme's card a minute later). [changed] (at every [WidgetClock.updateAll]) bumps a state the
 * session collects, so [read] builds its value again.
 */
internal object WidgetPrefs {
    private val version = MutableStateFlow(0)

    fun changed() { version.update { it + 1 } }

    @Composable
    fun <T> read(build: () -> T): T {
        val v by version.collectAsState()
        return remember(v) { build() }
    }
}

/** Opening the app from a widget: the tab, and for the Calendar the day to select. */
object WidgetLinks {
    const val EXTRA_TAB = "io.github.novapizza.licham.TAB"
    const val EXTRA_DATE = "io.github.novapizza.licham.DATE"

    fun open(context: Context, tab: Tab, date: SolarDate? = null): Intent =
        Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_TAB, tab.name)
            if (date != null) putExtra(EXTRA_DATE, date.toString())
            // A distinct data URI per target, so each day cell gets its own PendingIntent.
            data = Uri.parse("licham://${tab.name.lowercase()}/${date ?: ""}")
        }
}

/**
 * Widgets show "today": they are redrawn within ten minutes after midnight (a windowed alarm,
 * which waits for the phone to wake while it dozes), when the clock or time zone changes, when
 * the app goes to the background (a new palette or theme) and when the font size changes
 * ([FontScaleJob]).
 */
object WidgetClock {
    private const val ACTION_TICK = "io.github.novapizza.licham.WIDGET_TICK"

    fun schedule(context: Context) {
        FontScaleJob.schedule(context)
        val next = LocalDate.now().plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli() + 5_000
        // A plain inexact alarm got a one-hour window (dumpsys alarm, 2026-11-22: "window=+1h"); a set
        // window keeps the redraw within minutes of midnight without the exact-alarm permission.
        context.getSystemService(AlarmManager::class.java).setWindow(AlarmManager.RTC, next, 10 * 60_000L, tick(context))
    }

    private fun tick(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context, 0, Intent(context, WidgetTickReceiver::class.java).setAction(ACTION_TICK),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    suspend fun updateAll(context: Context) {
        WidgetFontScale.sync(context)
        WidgetPrefs.changed()
        TodaySheetWidget().updateAll(context)
        MonthWidget().updateAll(context)
    }

    /** [updateAll] from a broadcast receiver or an activity, off the main thread. */
    fun refresh(context: Context, done: () -> Unit = {}) {
        CoroutineScope(Dispatchers.Default).launch {
            try { updateAll(context.applicationContext) } finally { done() }
        }
    }
}

/** Midnight alarm, clock and time-zone changes: redraw the widgets and set the next alarm. */
class WidgetTickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val pending = goAsync()
        WidgetClock.schedule(context)
        WidgetClock.refresh(context) { pending.finish() }
    }
}

/**
 * Corner radius of home-screen widgets in dp: from Android 12 the system's
 * (system_app_widget_background_radius, which the device's theme sets), so the app's cards round
 * off like the widgets beside them; before Android 12, 20 dp (the app's cards).
 */
internal fun widgetCornerDp(context: Context): Float =
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        context.resources.getDimension(android.R.dimen.system_app_widget_background_radius) / context.resources.displayMetrics.density
    } else {
        20f
    }
