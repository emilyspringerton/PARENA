#!/usr/bin/env python3
"""ui_glyphs_gen.py -- stdlib/ui/glyphs.prn: the letters the 5x7 font cannot draw, as bitmaps, for the languages of ui/lang.prn.

Only what stdlib/shankpit/words.prn and the languages' own names use is baked, so run it again after changing a phrase in one of
these languages (SHANKPIT's `make test-lang` says when a letter is missing):

    python3 tools/ui_glyphs_gen.py FONTS_DIR

FONTS_DIR has these npm packages unpacked in it (npm pack NAME, then tar xzf), any folder names. All are SIL OFL 1.1, whose texts are
stdlib/ui/glyphs-OFL.txt:
    @fontsource/fusion-pixel-12px-proportional-{sc,tc,jp,kr} 5.3.1    a 12 px pixel font, each region's own shapes
    @fontsource/noto-sans-thai 5.3.1, @fontsource/noto-sans-devanagari 5.3.2    (600), baked finer than the screen and drawn smaller
Vietnamese has no font: its letters are the 5x7 font's own capitals (lang.prn's glyph-base), and here are their marks, drawn four
pixels to a cell.
Needs fonttools, brotli, uharfbuzz, freetype-py, Pillow.

A glyph is a cluster, not a code point: "ที่" is one letter with two marks, "क्ति" one shape out of four. HarfBuzz shapes each cluster
by itself here, so the game needs no shaping: it takes the longest cluster it has at each place, and adds up the widths."""
import glob, io, os, re, sys, unicodedata
import freetype, uharfbuzz as hb
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
STD = os.path.join(HERE, "..", "stdlib")
SHEETS = ["zh-Hans", "zh-Hant", "ja", "ko", "th", "vi", "hi"]          # in the order of lang.prn's lang-sheet
FONT = {"zh-Hans": ("fusion-pixel-12px-proportional-sc-*400-normal.woff2", 12), "zh-Hant": ("fusion-pixel-12px-proportional-tc-*400-normal.woff2", 12),
        "ja": ("fusion-pixel-12px-proportional-jp-*400-normal.woff2", 12), "ko": ("fusion-pixel-12px-proportional-kr-*400-normal.woff2", 12),
        "th": ("noto-sans-thai-thai-600-normal.woff2", 30), "hi": ("noto-sans-devanagari-devanagari-600-normal.woff2", 30)}
PER_PAGE = 48


def strings():
    """every language's column of words.prn, and the names on the buttons"""
    src = open(os.path.join(STD, "shankpit", "words.prn"), encoding="utf-8").read()
    lang = open(os.path.join(STD, "ui", "lang.prn"), encoding="utf-8").read()
    lit = r'"((?:[^"\\]|\\.)*)"'
    table = lambda fn: {int(a): b for a, b in re.findall(r'(\d+) ' + lit, re.search(r"\(defn " + fn + r" .*?\n(?=\(defn|;;)", lang, re.S).group(0))}
    names, codes = table("lang-name"), table("lang-code")
    out = {codes[i]: names[i] for i in codes}
    for body in re.findall(r"\(say-in l ((?:\s*" + lit + r")+)\)", src):
        for i, s in enumerate(re.findall(lit, body[0])):
            out[codes[i]] += "\n" + s
    return out


CONS = "[\u0915-\u0939\u0958-\u095f]\u093c?"
CLUSTER = {
    "th": re.compile("[\u0e01-\u0e2e][\u0e31\u0e34-\u0e3a\u0e47-\u0e4e]*\u0e33?|."),
    "hi": re.compile("(?:" + CONS + "\u094d)*" + CONS + "\u094d?[\u093a\u093b\u093e-\u094c\u094e\u094f\u0955-\u0957]*[\u0901-\u0903]*|[\u0904-\u0914][\u0901-\u0903]*|."),
}


def clusters(code, text):
    found = CLUSTER[code].findall(text) if code in CLUSTER else list(text)
    return sorted({c for c in found if ord(c[0]) > 127 and c != "\u200b"}, key=lambda c: (len(c), c))


class Shaper:
    def __init__(self, path, px):
        f = TTFont(path); f.flavor = None
        b = io.BytesIO(); f.save(b); data = b.getvalue()
        self.px, self.cmap = px, f.getBestCmap()
        self.font = hb.Font(hb.Face(data)); self.font.scale = (px * 64, px * 64)
        self.ft = freetype.Face(io.BytesIO(data)); self.ft.set_pixel_sizes(0, px)
        self.how = freetype.FT_LOAD_RENDER | (freetype.FT_LOAD_TARGET_MONO if px <= 16 else freetype.FT_LOAD_TARGET_LIGHT)

    def bake(self, text):
        """(advance, left, top above the baseline, image)"""
        for c in text:
            assert ord(c) in self.cmap, "U+%04X (%s) is not in the font" % (ord(c), c)
        b = hb.Buffer(); b.add_str(text); b.guess_segment_properties(); hb.shape(self.font, b, {})
        O = 3 * self.px
        im, x = Image.new("L", (8 * self.px, 6 * self.px)), 0
        for i, p in zip(b.glyph_infos, b.glyph_positions):
            assert i.codepoint, "no shape for " + text
            self.ft.load_glyph(i.codepoint, self.how)
            g = self.ft.glyph; bm = g.bitmap
            if bm.width:
                raw = bytes(bytearray(bm.buffer))
                gi = Image.frombytes("1", (bm.width, bm.rows), raw, "raw", "1", bm.pitch).convert("L") if bm.pixel_mode == freetype.FT_PIXEL_MODE_MONO else Image.frombytes("L", (bm.width, bm.rows), raw, "raw", "L", bm.pitch)
                im.paste(255, (O + round((x + p.x_offset) / 64) + g.bitmap_left, O - round(p.y_offset / 64) - g.bitmap_top), gi)
            x += p.x_advance
        im = im.point(lambda v: 255 if v >= 118 else 0)
        box = im.getbbox() or (O, O, O + 1, O + 1)
        return round(x / 64), box[0] - O, O - box[1], im.crop(box)


# ---- Vietnamese: the marks over, under and beside a capital of the 5x7 font, four pixels to a cell
TOP = 18                                                             # pixels over the capitals


def viet(ch):
    parts = unicodedata.normalize("NFD", ch)
    im = Image.new("L", (26, TOP + 28 + 7)); d = ImageDraw.Draw(im)
    marks = "bar" if ch == "\u0110" else parts[1:]
    line = lambda *p: d.line(p, fill=255, width=3)
    if marks == "bar":
        d.rectangle((0, TOP + 12, 11, TOP + 15), fill=255)
        marks = ""
    hat = any(m in marks for m in "\u0302\u0306")
    y = TOP - (12 if hat else 3)                                     # where a tone's foot is
    for m in marks:
        if m == "\u0302": line(3, TOP - 4, 9, TOP - 9); line(10, TOP - 9, 16, TOP - 4)
        elif m == "\u0306": d.arc((3, TOP - 16, 16, TOP - 3), 15, 165, fill=255, width=3)
        elif m == "\u031b": d.rectangle((20, TOP - 1, 23, TOP + 3), fill=255); d.rectangle((17, TOP + 3, 21, TOP + 5), fill=255)
        elif m == "\u0301": line(8, y, 13, y - 5)
        elif m == "\u0300": line(6, y - 5, 11, y)
        elif m == "\u0309": line(7, y - 5, 11, y - 5); line(12, y - 4, 9, y)
        elif m == "\u0303": line(3, y - 1, 6, y - 4); line(6, y - 4, 12, y - 1); line(12, y - 1, 16, y - 4)
        elif m == "\u0323": d.rectangle((8, TOP + 30, 11, TOP + 33), fill=255)
        else: raise SystemExit("no mark for U+%04X" % ord(m))
    box = im.getbbox()
    return 24, box[0], TOP + 28 - box[1], im.crop(box)


def packed(im):
    w, h = im.size
    px = im.load()
    out = ""
    for y in range(h):
        bits = "".join("1" if px[x, y] else "0" for x in range(w))
        bits += "0" * (-w % 8)
        out += "%0*x" % (len(bits) // 4, int(bits, 2))
    return out


def main():
    fonts = sys.argv[1]
    text = strings()
    out = [""";; stdlib/ui/glyphs.prn -- GENERATED by tools/ui_glyphs_gen.py from stdlib/shankpit/words.prn; do not edit by hand.
;;
;; The letters the 5x7 font cannot draw, for the languages of ui/lang.prn that need them: a sheet a language (lang-sheet), in pages.
;; A page is glyphs, each `text advance left top width height rows`, with a blank between everything: the text it draws (one letter
;; and its marks, or one joined shape), how far it moves the pen, where its box is from the pen and the baseline, and the rows of the
;; box in hex, each padded to a byte. How big a sheet's pixel is on the screen is lang.prn's sheet-pixel.
;;
;; Made from fonts under the SIL Open Font License 1.1, whose notices are in stdlib/ui/glyphs-OFL.txt.
(module ui/glyphs)
(export glyph-pages glyph-page)
"""]
    count = []
    for n, code in enumerate(SHEETS):
        want = clusters(code, text[code])
        if code == "vi":
            bake = viet
        else:
            pat, px = FONT[code]
            hit = [p for p in glob.glob(os.path.join(fonts, "**", pat), recursive=True)]
            assert hit, "no " + pat + " under " + fonts
            bake = Shaper(hit[0], px).bake
        rows = []
        for c in want:
            adv, left, top, im = bake(c)
            rows.append("%s %d %d %d %d %d %s" % (c, adv, left, top, im.size[0], im.size[1], packed(im)))
        pages = [rows[i:i + PER_PAGE] for i in range(0, len(rows), PER_PAGE)]
        out.append("\n;; ---- %s: %d" % (code, len(rows)))
        for k, page in enumerate(pages):
            out.append('(defn sheet-%d-%d [] : String\n  "%s")' % (n, k, " ".join(page)))
        out.append("(defn sheet-%d [(p : I32)] : String\n  (case p %s \"\"))" % (n, " ".join("%d (sheet-%d-%d)" % (k, n, k) for k in range(len(pages)))))
        count.append(len(pages))
        print("%-8s %4d glyphs, %2d pages" % (code, len(rows), len(pages)))
    out.append("\n(defn glyph-pages [(sheet : I32)] : I32 (case sheet %s 0))" % " ".join("%d %d" % x for x in enumerate(count)))
    out.append("(defn glyph-page [(sheet : I32) (p : I32)] : String\n  (case sheet %s \"\"))\n" % " ".join("%d (sheet-%d p)" % (n, n) for n in range(len(SHEETS))))
    path = os.path.join(STD, "ui", "glyphs.prn")
    open(path, "w", encoding="utf-8").write("\n".join(out))
    print("wrote", os.path.normpath(path), os.path.getsize(path), "bytes")


main()
