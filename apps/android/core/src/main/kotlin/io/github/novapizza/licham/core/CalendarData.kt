package io.github.novapizza.licham.core

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

// Models of the JSON files in shared/data (packaged as Java resources by core/build.gradle.kts).

@Serializable
data class CalendarJson(
    val can: List<String>,
    val chi: List<String>,
    val chiEmoji: Map<String, String>,
    val weekDays: List<String>,
    val weekDaysShort: List<String>,
    val gioHoangDao: GioHoangDaoJson,
    val truc: TrucJson,
    /** "Việc nên làm" rules in display order (calendar.json's "$activities" says how they are read). */
    val activities: List<ActivityJson>,
    /** Named sets of lunar days avoided for big affairs (Tam Nương, Nguyệt Kỵ). */
    val kyDays: Map<String, KyDaysJson> = emptyMap(),
)

@Serializable
data class GioHoangDaoJson(val byDayChi: List<List<Int>>)

@Serializable
data class TrucJson(
    val names: List<String>,
    val monthChiStart: List<Int>,
    val good: List<String>,
    val bad: List<String>,
)

/** One activity: the conditions it needs ("nên") and those it avoids ("kiêng"). */
@Serializable
data class ActivityJson(
    val key: String,
    val label: String,
    val good: Boolean = false,
    val truc: List<String>? = null,
    val orTruc: List<String> = emptyList(),
    val lunarDays: List<Int>? = null,
    val avoidCan: List<String> = emptyList(),
    val avoidChi: List<String> = emptyList(),
    val avoidTruc: List<String> = emptyList(),
    val avoidKy: List<String> = emptyList(),
) {
    /** Whether the activity suits a day with this trực, rating, lunar day and can chi. */
    fun suits(truc: String, rating: Rating, lunarDay: Int, can: String, chi: String, kyDays: Map<String, KyDaysJson>): Boolean {
        if (lunarDays != null && lunarDay !in lunarDays) return false
        val base = (!good || rating == Rating.GOOD) && (this.truc == null || truc in this.truc)
        if (!base && truc !in orTruc) return false
        if (can in avoidCan || chi in avoidChi || truc in avoidTruc) return false
        return avoidKy.none { lunarDay in (kyDays[it]?.days ?: emptyList()) }
    }
}

@Serializable
data class KyDaysJson(val label: String, val days: List<Int>)

@Serializable
data class DayNamesJson(val solar: Map<String, String> = emptyMap(), val lunar: Map<String, String> = emptyMap())

@Serializable
data class HolidaysJson(
    val lunar: Map<String, String>,
    val solar: Map<String, String>,
    /** First year a solar holiday counts (24/11 from 2026, 27/7 from 2027). */
    val solarSince: Map<String, Int> = emptyMap(),
    /** Commemorative and lesser traditional days: printed, not red. */
    val observances: DayNamesJson = DayNamesJson(),
    /** Temple festivals (main day): printed, not red. */
    val festivals: DayNamesJson = DayNamesJson(),
) {
    /** The solar holiday on [date], honouring [solarSince]. */
    fun solarHoliday(date: SolarDate): String? {
        val key = "${date.day}-${date.month}"
        return if (date.year >= (solarSince[key] ?: 0)) solar[key] else null
    }

    /**
     * The commemorative days and festivals of a day, observances first. A leap month has none of
     * the lunar ones; a solar observance gives way to the same day's holiday (27/7 from 2027).
     */
    fun observancesOf(date: SolarDate, lunar: LunarDate): List<Pair<String, EventKind>> {
        val out = ArrayList<Pair<String, EventKind>>(2)
        val solarKey = "${date.day}-${date.month}"
        observances.solar[solarKey]?.takeIf { solarHoliday(date) == null }?.let { out += it to EventKind.OBSERVANCE }
        if (!lunar.leap) {
            val lunarKey = "${lunar.day}-${lunar.month}"
            observances.lunar[lunarKey]?.let { out += it to EventKind.OBSERVANCE_LUNAR }
            festivals.lunar[lunarKey]?.let { out += it to EventKind.FESTIVAL }
        }
        return out
    }
}

@Serializable
data class ElementJson(val name: String, val color: String, val generatedBy: String)

@Serializable
data class NapAmJson(val name: String, val element: String)

@Serializable
data class MenhJson(
    val cycleStartYear: Int,
    val elements: Map<String, ElementJson>,
    val napAm: List<NapAmJson>,
    val birthDateMin: String,
)

@Serializable
data class PresetEventJson(val id: String, val title: String, val lunarDay: Int, val lunarMonth: Int)

@Serializable
data class PresetJson(
    val id: String,
    val label: String,
    val description: String,
    val emoji: String,
    val events: List<PresetEventJson>,
)

@Serializable
data class PresetsJson(val presets: List<PresetJson>)

@Serializable
data class LunarYearsJson(val firstYear: Int, val years: List<Int>)

@Serializable
data class PaletteJson(val light: Map<String, String>, val dark: Map<String, String>)

@Serializable
data class BaseColorsJson(val light: Map<String, String>, val dark: Map<String, String>)

@Serializable
data class TokensJson(
    val base: BaseColorsJson,
    val palettes: Map<String, PaletteJson>,
    @SerialName("descriptions") val descriptions: Map<String, String> = emptyMap(),
)

/** The shared data, loaded once from the classpath. */
object CalendarData {
    private val json = Json { ignoreUnknownKeys = true }

    private inline fun <reified T> load(name: String): T {
        val stream = CalendarData::class.java.classLoader.getResourceAsStream(name)
            ?: error("$name is not on the classpath (core/build.gradle.kts packages shared/data and shared/design)")
        return json.decodeFromString(stream.bufferedReader(Charsets.UTF_8).use { it.readText() })
    }

    val calendar: CalendarJson by lazy { load("calendar.json") }
    val holidays: HolidaysJson by lazy { load("holidays.json") }
    val menh: MenhJson by lazy { load("menh.json") }
    val presets: PresetsJson by lazy { load("presets.json") }
    val lunarYears: LunarYearsJson by lazy { load("lunar-years.json") }
    val tokens: TokensJson by lazy { load("tokens.json") }
}
