package io.github.novapizza.licham.ui

import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Image
import androidx.compose.foundation.LocalIndication
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.WindowInsetsSides
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.only
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AutoAwesome
import androidx.compose.material.icons.filled.CalendarToday
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.outlined.AutoAwesome
import androidx.compose.material.icons.outlined.CalendarToday
import androidx.compose.material.icons.outlined.GridView
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import io.github.novapizza.licham.AppState
import io.github.novapizza.licham.R
import io.github.novapizza.licham.Tab
import java.time.LocalDateTime

private data class NavItem(val tab: Tab, val label: String, val icon: ImageVector, val iconOn: ImageVector)

private val NAV = listOf(
    NavItem(Tab.TODAY, "Hôm nay", Icons.Outlined.CalendarToday, Icons.Filled.CalendarToday),
    NavItem(Tab.CALENDAR, "Lịch", Icons.Outlined.GridView, Icons.Filled.GridView),
    NavItem(Tab.EVENTS, "Sự kiện", Icons.Outlined.AutoAwesome, Icons.Filled.AutoAwesome),
)

/** Height of the floating bar's pill and of the Tiện ích button beside it. */
private val BAR_HEIGHT = 64.dp

/** Gap between the floating bar and the system navigation bar. */
private val BAR_MARGIN = 12.dp

/** Springs of Material 3 Expressive's standard motion scheme (spatial: sizes and shapes; effects: colours). */
private fun <T> spatial() = spring<T>(dampingRatio = 0.7f, stiffness = Spring.StiffnessMediumLow)
private fun <T> effects() = spring<T>(dampingRatio = 1f, stiffness = Spring.StiffnessMedium)

/**
 * Phones (< 600 dp wide) and an unfolded foldable (book: two phone-like panes split at the hinge,
 * see Panes.kt): a floating bar over the bottom of the content, Material 3 Expressive style: a pill
 * with the three tabs (the current one expanded with its label) and the logo button beside it,
 * which opens Tiện ích. Other windows from 600 dp: a slim left rail, as the web app.
 */
@Composable
fun AppScaffold(state: AppState, now: LocalDateTime) {
    val c = LocalLichAmColors.current
    BoxWithConstraints(Modifier.fillMaxSize().background(c.bg)) {
        // wide = rail and the tablet type scale; a book window keeps the phone styles in each pane.
        val wide = LocalHinge.current == null && maxWidth >= 600.dp
        val content: @Composable (Modifier) -> Unit = { mod ->
            AnimatedContent(
                targetState = state.tab,
                modifier = mod,
                transitionSpec = {
                    (fadeIn(tween(200, delayMillis = 60)) + scaleIn(spatial(), initialScale = 0.97f)) togetherWith fadeOut(tween(90))
                },
                label = "tab",
            ) { tab ->
                Box(Modifier.fillMaxSize()) {
                    when (tab) {
                        Tab.TODAY -> TodayScreen(state, now, wide)
                        Tab.CALENDAR -> CalendarScreen(state, now, wide)
                        Tab.EVENTS -> EventsScreen(state, wide)
                        Tab.TOOLS -> ToolsScreen(state, wide)
                    }
                }
            }
        }
        if (!wide) {
            val navBar = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding()
            CompositionLocalProvider(LocalBottomBarSpace provides navBar + BAR_MARGIN + BAR_HEIGHT + 8.dp) {
                content(Modifier.fillMaxSize().statusBarsPadding())
            }
            FloatingBar(state, Modifier.align(Alignment.BottomCenter).navigationBarsPadding().padding(bottom = BAR_MARGIN))
        } else {
            Row(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.safeDrawing.only(WindowInsetsSides.Horizontal))) {
                Rail(state)
                content(Modifier.weight(1f).fillMaxHeight().statusBarsPadding().navigationBarsPadding())
            }
        }
        AppSheets(state)
    }
}

/** The three tabs in a floating pill, and the Tiện ích button beside it. */
@Composable
private fun FloatingBar(state: AppState, modifier: Modifier) {
    val c = LocalLichAmColors.current
    // Fixed width (the window less 16 dp each side): switching tabs moves nothing but the pills inside.
    Row(modifier.fillMaxWidth().padding(horizontal = 16.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
        Row(
            Modifier.weight(1f).height(BAR_HEIGHT).webShadow(Pill, float = true).clip(Pill).background(c.surface)
                .border(1.dp, c.line, Pill).padding(8.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            NAV.forEach { item -> BarItem(item, state.tab == item.tab) { state.selectTab(item.tab) } }
        }
        ToolsButton(state.tab == Tab.TOOLS) { state.selectTab(Tab.TOOLS) }
    }
}

/** A tab in the floating bar: the icon alone; the current tab grows (spring) into a filled pill with its label. */
@Composable
private fun RowScope.BarItem(item: NavItem, active: Boolean, onClick: () -> Unit) {
    val c = LocalLichAmColors.current
    val interaction = remember { MutableInteractionSource() }
    val bg by animateColorAsState(if (active) c.brand else Color.Transparent, effects(), label = "tabBg")
    val fg by animateColorAsState(if (active) c.onBrand else c.fg2, effects(), label = "tabFg")
    val share by animateFloatAsState(if (active) 2.2f else 1f, spatial(), label = "tabShare")
    Row(
        Modifier
            .weight(share)
            .pressSpring(interaction, 0.9f)
            .fillMaxHeight()
            .clip(Pill)
            .background(bg)
            .clickable(interactionSource = interaction, indication = LocalIndication.current, role = Role.Tab, onClick = onClick)
            .semantics { selected = active; contentDescription = item.label },
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(if (active) item.iconOn else item.icon, null, Modifier.size(22.dp), tint = fg)
        if (active) {
            Spacer(Modifier.width(8.dp))
            Text(item.label, color = fg, fontSize = 15.sp, lineHeight = 15.sp, fontWeight = FontWeight.Bold, maxLines = 1)
        }
    }
}

/**
 * The logo as the bar's companion button (Tiện ích): a rounded square that morphs into a circle
 * when Tiện ích is open, and squashes while pressed.
 */
@Composable
private fun ToolsButton(active: Boolean, onClick: () -> Unit) {
    val c = LocalLichAmColors.current
    val interaction = remember { MutableInteractionSource() }
    val pressed by interaction.collectIsPressedAsState()
    val corner by animateDpAsState(
        when { active -> BAR_HEIGHT / 2; pressed -> 26.dp; else -> 20.dp },
        spring(dampingRatio = 0.5f, stiffness = Spring.StiffnessMediumLow),
        label = "toolsShape",
    )
    val shape = RoundedCornerShape(corner)
    Box(
        Modifier
            .pressSpring(interaction, 0.9f)
            .size(BAR_HEIGHT)
            .webShadow(shape, float = true)
            .clip(shape)
            .background(c.logo)
            .clickable(interactionSource = interaction, indication = LocalIndication.current, role = Role.Tab, onClick = onClick)
            .semantics { selected = active; contentDescription = "Tiện ích và cài đặt" },
        contentAlignment = Alignment.Center,
    ) {
        Image(painterResource(R.drawable.ic_launcher_foreground), null, Modifier.size(56.dp))
    }
}

/** The logo (rounded-xl); active: ring-2 ring-brand ring-offset-2 ring-offset-surface. */
@Composable
private fun Logo(active: Boolean, size: Int) {
    val c = LocalLichAmColors.current
    Box(
        Modifier.size((size + 8).dp).then(if (active) Modifier.border(2.dp, c.brand, RoundedCornerShape(16.dp)) else Modifier),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(size.dp).clip(RoundedCornerShape(12.dp)).background(c.logo), contentAlignment = Alignment.Center) {
            Image(painterResource(R.drawable.ic_launcher_foreground), null, Modifier.size((size * 1.5f).dp))
        }
    }
}

/** A tab in the rail: icon in a pill, label below. */
@Composable
private fun TabButton(item: NavItem, active: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val c = LocalLichAmColors.current
    val interaction = remember { MutableInteractionSource() }
    val pill by animateColorAsState(if (active) c.brandSoft else Color.Transparent, effects(), label = "railPill")
    val width by animateDpAsState(if (active) 56.dp else 40.dp, spatial(), label = "railWidth")
    Column(
        modifier.clickable(interactionSource = interaction, indication = null, role = Role.Tab, onClick = onClick).padding(top = 8.dp, bottom = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Box(Modifier.pressSpring(interaction, 0.9f).width(width).height(32.dp).clip(Pill).background(pill), contentAlignment = Alignment.Center) {
            Icon(if (active) item.iconOn else item.icon, null, Modifier.size(20.dp), tint = if (active) c.brand else c.fg2)
        }
        Spacer(Modifier.height(4.dp))
        Text(item.label, color = if (active) c.fg else c.fg2, fontSize = 11.sp, lineHeight = 11.sp, fontWeight = if (active) FontWeight.Bold else FontWeight.Medium)
    }
}

@Composable
private fun Rail(state: AppState) {
    val c = LocalLichAmColors.current
    Row(Modifier.fillMaxHeight()) {
        Column(
            Modifier.width(88.dp).fillMaxHeight().background(c.surface).statusBarsPadding().padding(top = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Box(Modifier.clip(RoundedCornerShape(16.dp)).clickable { state.selectTab(Tab.TOOLS) }.semantics { contentDescription = "Tiện ích và cài đặt" }) { Logo(state.tab == Tab.TOOLS, 40) }
            Spacer(Modifier.height(16.dp))
            NAV.forEach { item -> TabButton(item, state.tab == item.tab, Modifier.fillMaxWidth().padding(horizontal = 8.dp)) { state.selectTab(item.tab) } }
        }
        Box(Modifier.width(1.dp).fillMaxHeight().background(c.line))
    }
}
