package net.chreekat.chartta.core

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.BoxWithConstraintsScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import org.json.JSONArray
import org.json.JSONObject

/** The key lattice, after the MPD's; see DESIGN.md. */
private val keyHeight = 56.dp
private val edgeMargin = 8.dp
private val boxMargin = 2.dp
private val boxWidth = 2.5.dp
private val keyWidth = 88.dp
private const val columnSlots = 6
private const val rowsBelow = 2.3f
private const val columnsInset = 1.4f

/** The bottom of the side columns' last slot above the display's bottom. */
private val columnBottom = keyHeight * (rowsBelow - 0.5f)

/** The top row's bottom above the display's: just above L1 and R1. */
private val topRowBottom = columnBottom + keyHeight * columnSlots

/** The present position window's bottom above the display's: just above the bottom row. */
private val positionWindowBottom = keyHeight + edgeMargin

/** The one style of all text the chrome draws over the map. */
fun labelStyle(ink: Color, size: Float = 14f) =
    TextStyle(color = ink, fontFamily = FontFamily.Monospace, fontSize = size.sp, lineHeight = 1.15.em)

private val paper = Color.Black

/**
 * The display: the map, and over its edges the keys, menus and windows of [screen], every press sent to the
 * core as the event the screen gave it.
 */
@Composable
fun Shell(screen: JSONObject, map: MapHandle, send: (JSONObject) -> Unit) {
    val rgb = screen.getJSONArray("ink")
    val ink = Color(rgb.getInt(0), rgb.getInt(1), rgb.getInt(2))
    val keys = screen.getJSONObject("keys")
    val routeMenu = screen.optJSONObject("routeMenu")
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val width = maxWidth
        val height = maxHeight
        val slotWidth = width / (2 * columnsInset + 3)
        val rowInset = slotWidth * (columnsInset - 0.5f)
        val density = LocalDensity.current
        // The route menu's preview map's window: above the top row, across the display.
        val previewBottom = height - topRowBottom - keyHeight - edgeMargin
        val previewPadding = with(density) {
            val margin = (edgeMargin + 12.dp).toPx()
            Rect(margin, margin, margin, (height - previewBottom).toPx() + 12.dp.toPx())
        }
        MapPane(
            screen.getJSONObject("map"),
            ink,
            routeMenu?.optJSONArray("preview"),
            previewPadding,
            map,
            send,
        )
        if (screen.getBoolean("grid")) Grid(ink)
        screen.text("gridStatus")?.let {
            Readout(it, ink, 11.5f, Modifier.align(Alignment.BottomEnd).offset(x = -edgeMargin, y = -(topRowBottom + 12.dp)))
        }
        // RTM and PT MENU are pages of their own, RTM's showing the map in its preview window only.
        when (screen.getString("page")) {
            "pointMenu" -> Box(Modifier.fillMaxSize().background(paper).pointerInput(Unit) { detectTapGestures { } })
            "routeMenu" -> {
                Box(
                    Modifier.fillMaxSize().pointerInput(Unit) { detectTapGestures { } },
                )
                Box(
                    Modifier.align(Alignment.BottomStart).fillMaxWidth().height(height - previewBottom).background(paper),
                )
                Box(
                    Modifier.padding(edgeMargin).fillMaxWidth().height(previewBottom - edgeMargin)
                        .border(boxWidth, ink),
                )
            }
        }
        routeMenu?.let { RouteMenuBand(it, ink, slotWidth, rowInset, send) }
        screen.optJSONObject("pointMenu")?.let { PointRows(it, ink, send) }
        screen.optJSONObject("routeWindow")?.let { RouteWindow(it, ink, send) }
        screen.optJSONObject("confirm")?.let { Confirm(it, ink, send) }
        screen.optJSONObject("dragMenu")?.let { DragMenu(it, ink, map, send) }

        KeyRow(keys.getJSONArray("top"), ink, slotWidth, rowInset, top = true, bottom = topRowBottom, send)
        KeyColumn(keys.getJSONArray("left"), ink, left = true, send)
        KeyColumn(keys.getJSONArray("right"), ink, left = false, send)
        KeyRow(keys.getJSONArray("bottom"), ink, slotWidth, rowInset, top = false, bottom = 0.dp, send)
        screen.text("commandHeading")?.let {
            Readout(it, ink, 16f, Modifier.align(Alignment.BottomCenter).offset(y = -(edgeMargin + boxMargin + boxWidth + 1.dp)))
        }
        for ((name, indicator) in listOf("pointMenu" to topRowBottom, "routeMenu" to 0.dp)) {
            screen.optJSONObject(name)?.optJSONObject("page")?.let { page ->
                BasicText(
                    "${page.getInt("page")}/${page.getInt("pages")}",
                    Modifier.align(Alignment.BottomStart).offset(x = rowInset + slotWidth - 12.dp, y = -(indicator + edgeMargin)),
                    labelStyle(ink).copy(background = paper),
                )
            }
        }

        // Each window at a place of its own, whatever else shows.
        screen.optJSONObject("waypointStatus")?.let {
            WaypointStatus(it, ink, Modifier.align(Alignment.BottomStart).offset(x = rowInset, y = -(positionWindowBottom + 40.dp)))
        }
        screen.optJSONObject("presentPosition")?.let { window ->
            Window(
                ink,
                Modifier.align(Alignment.BottomCenter).offset(y = -positionWindowBottom).padding(horizontal = edgeMargin)
                    .fillMaxWidth().alpha(if (window.getBoolean("stale")) 0.5f else 1f),
            ) {
                for (line in window.getJSONArray("lines").strings()) BasicText(line, style = labelStyle(ink))
            }
        }
        screen.optJSONObject("status")?.let {
            StatusWindow(
                it,
                ink,
                Modifier.align(Alignment.BottomCenter).offset(y = -positionWindowBottom).padding(horizontal = edgeMargin)
                    .fillMaxWidth(),
                send,
            )
        }
        val advisories = screen.getJSONArray("advisories").strings()
        if (advisories.isNotEmpty()) {
            Row(Modifier.fillMaxWidth().background(paper).padding(edgeMargin), Arrangement.SpaceBetween) {
                Column { for (line in advisories) BasicText(line, style = labelStyle(ink)) }
                SoftKey("CLR", "plain", ink) { send(screen.getJSONObject("clearAdvisories")) }
            }
        }
        if (screen.getBoolean("bezel")) Bezel(ink, slotWidth, rowInset)
    }
}

/**
 * A soft key's label: boxed while its option is on, in inverse video while its action runs, boxed dimly while
 * the page it opens has one of its own over it, barred while it can't be pressed.
 */
@Composable
fun SoftKey(
    label: String,
    display: String,
    ink: Color,
    modifier: Modifier = Modifier,
    opensSubPage: Boolean = false,
    underlined: Boolean = false,
    onPress: () -> Unit,
) {
    val inverse = display == "inverse"
    val framed = when (display) {
        "boxed" -> Modifier.border(boxWidth, ink)
        "partial" -> Modifier.border(boxWidth, ink.copy(alpha = 0.5f))
        "disabled" -> Modifier.border(boxWidth, Color.Transparent).alpha(0.5f)
        else -> Modifier.border(boxWidth, Color.Transparent)
    }
    Column(
        modifier.clickable(enabled = display != "disabled", indication = null, interactionSource = null, onClick = onPress),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        if (opensSubPage) {
            Canvas(Modifier.size(12.dp, 8.dp)) {
                val arrow = androidx.compose.ui.graphics.Path().apply {
                    moveTo(0f, 0f)
                    lineTo(size.width, size.height / 2)
                    lineTo(0f, size.height)
                    close()
                }
                drawPath(arrow, paper)
                drawPath(arrow, ink, style = Stroke(1.5.dp.toPx()))
            }
        }
        BasicText(
            label,
            framed.padding(boxWidth + boxMargin).background(if (inverse) ink else paper),
            labelStyle(if (inverse) paper else ink).copy(
                textDecoration = if (underlined && display != "boxed") TextDecoration.Underline else null,
            ),
        )
    }
}

@Composable
private fun Key(key: JSONObject, ink: Color, modifier: Modifier, send: (JSONObject) -> Unit) =
    SoftKey(
        key.getString("label"),
        key.getString("display"),
        ink,
        modifier,
        opensSubPage = key.optBoolean("opensSubPage"),
        underlined = key.optBoolean("underlined"),
    ) { send(key.getJSONObject("event")) }

/** A side column's keys, one on each line, against the edge. */
@Composable
private fun BoxWithConstraintsScope.KeyColumn(keys: JSONArray, ink: Color, left: Boolean, send: (JSONObject) -> Unit) {
    Column(
        Modifier.align(if (left) Alignment.BottomStart else Alignment.BottomEnd).offset(y = -columnBottom)
            .height(keyHeight * columnSlots),
        horizontalAlignment = if (left) Alignment.Start else Alignment.End,
    ) {
        for (key in keys.objects()) {
            Box(Modifier.height(keyHeight), Alignment.Center) {
                if (key != null) Key(key, ink, Modifier.padding(horizontal = edgeMargin), send)
            }
        }
    }
}

/** A row's four keys, each on its line, or beside it where the core says so. */
@Composable
private fun BoxWithConstraintsScope.KeyRow(
    keys: JSONArray,
    ink: Color,
    slotWidth: Dp,
    rowInset: Dp,
    top: Boolean,
    bottom: Dp,
    send: (JSONObject) -> Unit,
) {
    Row(Modifier.align(Alignment.BottomStart).offset(x = rowInset, y = -bottom).height(keyHeight)) {
        for (key in keys.objects()) {
            Box(Modifier.width(slotWidth).height(keyHeight)) {
                if (key != null) {
                    val vertical = if (top) Alignment.Top else Alignment.Bottom
                    val (alignment, shift) = when (key.getString("anchor")) {
                        "endsAtCenter" -> Alignment.BottomEnd to -slotWidth / 2
                        "startsAtCenter" -> Alignment.BottomStart to slotWidth / 2
                        else -> (if (top) Alignment.TopCenter else Alignment.BottomCenter) to 0.dp
                    }
                    Key(
                        key,
                        ink,
                        Modifier.align(alignment).offset(x = shift).padding(vertical = edgeMargin)
                            .then(if (vertical == Alignment.Top) Modifier else Modifier),
                        send,
                    )
                }
            }
        }
    }
}

/** A readout in a rounded box, as the TSD draws the command heading and the grid status. */
@Composable
private fun Readout(text: String, ink: Color, size: Float, modifier: Modifier) =
    BasicText(
        text,
        modifier.background(paper, RoundedCornerShape(3.dp)).border(1.5.dp, ink, RoundedCornerShape(3.dp))
            .padding(horizontal = 4.dp, vertical = 1.dp),
        labelStyle(ink, size),
    )

/** An information window: text on the background color in a frame. */
@Composable
private fun Window(ink: Color, modifier: Modifier, content: @Composable () -> Unit) =
    Column(
        modifier.background(paper, RoundedCornerShape(3.dp)).border(boxWidth, ink, RoundedCornerShape(3.dp))
            .padding(horizontal = 4.dp + boxWidth, vertical = 2.dp + boxWidth),
    ) { content() }

/** The window of the point navigation heads to: its number and distance, and under them the closing speed and ETE. */
@Composable
private fun WaypointStatus(window: JSONObject, ink: Color, modifier: Modifier) =
    Window(ink, modifier) {
        Row(verticalAlignment = Alignment.Bottom) {
            BasicText(window.getString("index"), style = labelStyle(ink))
            BasicText(window.getString("distance"), style = labelStyle(ink, 19f))
            BasicText(window.getString("unit"), style = labelStyle(ink))
        }
        Row(Modifier.widthIn(min = 150.dp), Arrangement.SpaceBetween) {
            BasicText(window.getString("closing"), style = labelStyle(ink, 19f))
            BasicText(window.text("ete") ?: "", style = labelStyle(ink, 19f))
        }
    }

/** The status window: a line, a review, or a prompt for a choice or for text. */
@Composable
private fun StatusWindow(status: JSONObject, ink: Color, modifier: Modifier, send: (JSONObject) -> Unit) =
    Window(ink, modifier) {
        when (status.getString("kind")) {
            "choice" -> {
                val labels = status.getJSONArray("labels").strings()
                val choices = status.getJSONArray("choices").objects()
                Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
                    for ((label, choice) in labels.zip(choices)) {
                        SoftKey(label, "plain", ink) { send(choice!!) }
                    }
                }
                BasicText(status.getString("text"), style = labelStyle(ink))
            }
            "text" -> {
                var entered by remember(status.getString("text")) { mutableStateOf(status.getString("initial")) }
                val focus = remember { FocusRequester() }
                val limit = status.getInt("limit")
                LaunchedEffect(status.getString("text")) { focus.requestFocus() }
                Row {
                    BasicText(status.getString("text") + " ", style = labelStyle(ink))
                    BasicTextField(
                        entered,
                        { entered = it.uppercase().take(limit) },
                        Modifier.focusRequester(focus).weight(1f),
                        textStyle = labelStyle(ink),
                        cursorBrush = SolidColor(ink),
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(
                            capitalization = KeyboardCapitalization.Characters,
                            autoCorrectEnabled = false,
                            imeAction = ImeAction.Done,
                        ),
                        keyboardActions = KeyboardActions(onDone = { send(event("text").put("text", entered)) }),
                    )
                }
            }
            else -> BasicText(status.getString("text"), style = labelStyle(ink))
        }
    }

/** A menu's frame over some of a column's slots, its title on the frame. */
@Composable
private fun BoxWithConstraintsScope.Menu(
    title: String,
    ink: Color,
    left: Boolean,
    first: Int,
    count: Int,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit,
) {
    Column(
        Modifier.align(if (left) Alignment.BottomStart else Alignment.BottomEnd)
            .offset(y = -(columnBottom + keyHeight * (columnSlots - first - count)))
            .height(keyHeight * count).widthIn(min = keyWidth).background(paper).border(boxWidth, ink).then(modifier),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) { content() }
    BasicText(
        title,
        Modifier.align(if (left) Alignment.BottomStart else Alignment.BottomEnd)
            .offset(x = if (left) edgeMargin else -edgeMargin, y = -(columnBottom + keyHeight * (columnSlots - first) - 8.dp))
            .background(paper),
        labelStyle(ink, 11.5f),
    )
}

/** YES and NO, or NEW and DELETE, in place of the left column's keys. */
@Composable
private fun BoxWithConstraintsScope.Confirm(menu: JSONObject, ink: Color, send: (JSONObject) -> Unit) {
    val items = menu.getJSONArray("items").objects().map { it!! }
    Menu(menu.getString("title"), ink, left = true, first = menu.getInt("first"), count = items.size) {
        for (item in items) {
            Box(Modifier.height(keyHeight), Alignment.Center) {
                Key(item, ink, Modifier.padding(horizontal = edgeMargin), send)
            }
        }
    }
}

/** A menu over a whole column whose face is a scale: a drag along it changes the value, a tap closes it. */
@Composable
private fun BoxWithConstraintsScope.DragMenu(menu: JSONObject, ink: Color, map: MapHandle, send: (JSONObject) -> Unit) {
    val kind = menu.getString("kind")
    Menu(
        menu.getString("title"),
        ink,
        left = menu.getString("edge") == "left",
        first = 0,
        count = columnSlots,
        modifier = Modifier
            .pointerInput(kind) { detectTapGestures { send(menu.getJSONObject("close")) } }
            .pointerInput(kind) {
                detectDragGestures { _, drag ->
                    val up = -drag.y / density
                    when (kind) {
                        // 64 dp of drag for one zoom level.
                        "zoom" -> map.zoomBy(-up / 64.0)
                        "brightness" -> send(event("dragBrightness").put("fraction", up / (columnSlots * keyHeight.value)))
                        "hue" -> send(event("dragHue").put("fraction", up / (columnSlots * keyHeight.value)))
                    }
                }
            },
    ) {
        Column(Modifier.fillMaxSize().padding(edgeMargin), Arrangement.SpaceBetween, Alignment.CenterHorizontally) {
            for (name in listOf("top", "middle", "bottom")) BasicText(menu.getString(name), style = labelStyle(ink))
        }
    }
}

/** Sends [forward] or [back] once for each [step] a drag has gone along a list. */
private fun Modifier.listSwipe(
    scroll: JSONObject,
    step: Float,
    vertical: Boolean,
    reversed: Boolean,
    send: (JSONObject) -> Unit,
): Modifier = pointerInput(scroll.getInt("at"), scroll.getInt("last")) {
    var gone = 0f
    detectDragGestures(onDragStart = { gone = 0f }) { _, drag ->
        gone += (if (vertical) drag.y else drag.x) * (if (reversed) -1 else 1)
        val pitch = step * density
        while (gone <= -pitch) {
            gone += pitch
            send(scroll.getJSONObject("forward"))
        }
        while (gone >= pitch) {
            gone -= pitch
            send(scroll.getJSONObject("back"))
        }
    }
}

/** The route's points in a window over the right column, the route running up it. */
@Composable
private fun BoxWithConstraintsScope.RouteWindow(window: JSONObject, ink: Color, send: (JSONObject) -> Unit) {
    val rows = window.getJSONArray("rows").objects()
    // The entries past each end are for a swipe to bring in.
    val shown = rows.drop(1).dropLast(1)
    Menu(
        window.getString("title"),
        ink,
        left = false,
        first = 1,
        count = shown.size,
        modifier = Modifier.listSwipe(window.getJSONObject("scroll"), keyHeight.value, vertical = true, reversed = true, send),
    ) {
        for (row in shown) {
            Box(Modifier.height(keyHeight), Alignment.Center) {
                if (row != null) Key(row, ink, Modifier.padding(horizontal = edgeMargin), send)
            }
        }
    }
}

/** The routes across the top row's slots, each name over its statistics. */
@Composable
private fun BoxWithConstraintsScope.RouteMenuBand(
    menu: JSONObject,
    ink: Color,
    slotWidth: Dp,
    rowInset: Dp,
    send: (JSONObject) -> Unit,
) {
    val columns = menu.getJSONArray("columns").objects().drop(1).dropLast(1)
    Row(
        Modifier.align(Alignment.BottomStart).offset(x = rowInset, y = -(topRowBottom - keyHeight * 2))
            .height(keyHeight * 3)
            .listSwipe(menu.getJSONObject("scroll"), slotWidth.value, vertical = false, reversed = false, send),
    ) {
        for (column in columns) {
            Column(Modifier.width(slotWidth), horizontalAlignment = Alignment.CenterHorizontally) {
                if (column != null) {
                    SoftKey(
                        column.getString("name"),
                        column.getString("display"),
                        ink,
                        underlined = column.getBoolean("current"),
                    ) { send(column.getJSONObject("event")) }
                    for (line in column.getJSONArray("stats").strings()) {
                        BasicText(line, style = labelStyle(ink, 11.5f))
                    }
                }
            }
        }
    }
}

/** The waypoints, one on each side key's line, each with its expand key at the right edge. */
@Composable
private fun BoxWithConstraintsScope.PointRows(menu: JSONObject, ink: Color, send: (JSONObject) -> Unit) {
    val rows = menu.getJSONArray("rows").objects().drop(1).dropLast(1)
    Column(
        Modifier.align(Alignment.BottomStart).offset(y = -columnBottom).fillMaxWidth().height(keyHeight * columnSlots)
            .listSwipe(menu.getJSONObject("scroll"), keyHeight.value, vertical = true, reversed = false, send),
    ) {
        for (row in rows) {
            Box(Modifier.height(keyHeight).fillMaxWidth()) {
                if (row != null) {
                    Column(
                        Modifier.align(Alignment.CenterStart).padding(start = edgeMargin)
                            .clickable(indication = null, interactionSource = null) { send(row.getJSONObject("event")) },
                    ) {
                        for (line in row.getJSONArray("lines").strings()) BasicText(line, style = labelStyle(ink))
                    }
                    SoftKey("◁", row.getString("display"), ink, Modifier.align(Alignment.CenterEnd).padding(end = edgeMargin)) {
                        send(row.getJSONObject("expand"))
                    }
                }
            }
        }
    }
}

/** The display grid: square, fixed to the screen, an intersection at its center. */
@Composable
private fun Grid(ink: Color) =
    Canvas(Modifier.fillMaxSize()) {
        val square = minOf(size.width, size.height) / 3
        val line = ink.copy(alpha = 0.5f)
        var x = size.width / 2 % square
        while (x < size.width) {
            drawLine(line, Offset(x, 0f), Offset(x, size.height), 1.dp.toPx())
            x += square
        }
        var y = size.height / 2 % square
        while (y < size.height) {
            drawLine(line, Offset(0f, y), Offset(size.width, y), 1.dp.toPx())
            y += square
        }
    }

/** The bezel's buttons, drawn at the edges on the lines the keys sit on. */
@Composable
private fun Bezel(ink: Color, slotWidth: Dp, rowInset: Dp) =
    Canvas(Modifier.fillMaxSize()) {
        val button = Size(4.dp.toPx(), 20.dp.toPx())
        for (slot in 0 until columnSlots) {
            val y = size.height - columnBottom.toPx() - (columnSlots - slot - 0.5f) * keyHeight.toPx() - button.height / 2
            drawRect(ink, Offset(0f, y), button)
            drawRect(ink, Offset(size.width - button.width, y), button)
        }
        for (slot in 0 until 4) {
            val x = rowInset.toPx() + (slot + 0.5f) * slotWidth.toPx() - button.height / 2
            drawRect(ink, Offset(x, size.height - button.width), Size(button.height, button.width))
        }
    }
