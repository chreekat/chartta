"""Builds Chartta Mono, the labels' typeface: Noto Sans Mono Bold with
every accented capital fitted to the capital line, and a line as tight
as the TSD's.

    python3 chartta_mono.py NotoSansMono.ttf CharttaMono-Bold.ttf
"""

import sys
import unicodedata

from fontTools import subset
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

# How far an accented capital may reach above the capital line, in capital
# heights: the line's room above it.
OVERSHOOT = 0.12

# A mark's size over a capital, against Noto's.
MARK_SCALE = 0.7

# The gap between a capital and its mark, against Noto's.
GAP_SCALE = 0.45

# The height of a line, in capital heights, as on the TSD.
LINE = 1.33

# Latin, its punctuation, and the arrows.
UNICODES = [*range(0x20, 0x250), *range(0x2000, 0x2070), *range(0x2190, 0x2200)]


def contours(glyph_set, name):
    """The glyph's outline, components drawn in, as one recording per contour."""
    pen = DecomposingRecordingPen(glyph_set)
    glyph_set[name].draw(pen)
    out, current = [], []
    for op, args in pen.value:
        current.append((op, args))
        if op in ("closePath", "endPath"):
            out.append(current)
            current = []
    return out


def replay(contour, pen):
    for op, args in contour:
        getattr(pen, op)(*args)


def bounds(glyph_set, contour):
    pen = BoundsPen(glyph_set)
    replay(contour, pen)
    return pen.bounds


def marks_only_above(char):
    """Whether [char] is a capital whose marks all sit above it."""
    parts = unicodedata.normalize("NFD", char)
    return (
        char.isupper()
        and len(parts) > 1
        and all(unicodedata.combining(c) == 230 for c in parts[1:])
    )


def fit(glyph_set, name, cap):
    """The capital [name] squeezed under OVERSHOOT: its marks shrunk and
    lowered, the letter shortened beneath them; None if it has no mark."""
    parts = [(c, bounds(glyph_set, c)) for c in contours(glyph_set, name)]
    # A mark's outline starts above the letter's middle; the letter's at the baseline.
    letter = [c for c, b in parts if b[1] < cap / 2]
    marks = [(c, b) for c, b in parts if b[1] >= cap / 2]
    if not marks:
        return None
    mark_bottom = min(b[1] for _, b in marks)
    mark_top = max(b[3] for _, b in marks)
    mark_center = sum((b[0] + b[2]) / 2 for _, b in marks) / len(marks)
    gap = (mark_bottom - cap) * GAP_SCALE
    letter_top = cap * (1 + OVERSHOOT) - (mark_top - mark_bottom) * MARK_SCALE - gap
    pen = TTGlyphPen(glyph_set)
    for c in letter:
        replay(c, TransformPen(pen, (1, 0, 0, letter_top / cap, 0, 0)))
    for c, _ in marks:
        # Scaled about its bottom center, then set on the gap over the letter.
        dx = mark_center * (1 - MARK_SCALE)
        dy = letter_top + gap - mark_bottom * MARK_SCALE
        replay(c, TransformPen(pen, (MARK_SCALE, 0, 0, MARK_SCALE, dx, dy)))
    return pen.glyph()


def build(source, target):
    font = TTFont(source)
    font = instancer.instantiateVariableFont(
        font,
        {
            a.axisTag: 700 if a.axisTag == "wght" else a.defaultValue
            for a in font["fvar"].axes
        },
    )
    options = subset.Options()
    options.layout_features = ["*"]
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=UNICODES)
    subsetter.subset(font)

    glyph_set = font.getGlyphSet()
    cap = font["OS/2"].sCapHeight
    glyf = font["glyf"]
    for code, name in font.getBestCmap().items():
        if marks_only_above(chr(code)):
            fitted = fit(glyph_set, name, cap)
            if fitted is not None:
                glyf[name] = fitted

    # The capitals centered in the line.
    room = round(cap * (LINE - 1) / 2)
    hhea, os2 = font["hhea"], font["OS/2"]
    hhea.ascent = os2.sTypoAscender = cap + room
    hhea.descent = os2.sTypoDescender = -room
    hhea.lineGap = os2.sTypoLineGap = 0

    # A modified font goes by a name of its own.
    for record in font["name"].names:
        if record.nameID in (1, 4, 16):
            record.string = "Chartta Mono"
        elif record.nameID == 6:
            record.string = "CharttaMono-Bold"
    font.save(target)


if __name__ == "__main__":
    build(sys.argv[1], sys.argv[2])
