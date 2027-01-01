"""The fighters BRAWLPIT already had a picture of (BRAWLPIT/apps/lobby/assets/sprites, 1024 x 1024), cut into the parts that move.

Coordinates are for the picture at 480 x 480. `body` is a rough line round the figure where its background has things in it; what is outside the
black outline is then flooded away. A part is one or more polygons; what no part claims is the torso. Each part turns about its pivot; `rest` is
where a limb points in the picture, in degrees: 0 down, 90 the way he faces, 180 up. z: back to front."""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

S = 2                                   # the work is done at 960
def poly(pts):
    m = Image.new('1', (480 * S, 480 * S)); ImageDraw.Draw(m).polygon([(x * S, y * S) for x, y in pts], fill=1); return np.array(m)

CUT = {
 'understudy': dict(key='blue', hip=(238, 262), foot=472, head_up=18, parts=dict(
    armB=dict(p=[[(148,14),(218,14),(220,52),(186,62),(192,118),(218,160),(206,176),(186,168),(156,110)]], at=(206,166), rest=190),
    head=dict(p=[[(188,62),(262,62),(262,150),(236,162),(214,158),(190,116)]], at=(222,158)),
    armF=dict(p=[[(240,150),(300,150),(345,136),(384,140),(392,160),(384,168),(340,166),(300,178),(242,182)]], at=(246,168), rest=88),
    legF=dict(p=[[(296,218),(352,186),(396,160),(412,144),(436,146),(434,166),(412,184),(360,214),(318,246),(296,250)]], at=(284,232), rest=115),
    legB=dict(p=[[(210,278),(264,278),(264,476),(214,476)]], at=(238,272), rest=0)),
    z=['armB','legB','legF','torso','head','armF']),
 'rosie': dict(key='line', holes=[(198,168),(194,160),(205,182)], ground=[(146,200,235),(128,186,226),(44,110,180),(70,150,205),(253,253,253),(250,218,130),(232,190,110),(60,140,60),(90,170,70),(30,90,45)], body=[(176,60),(188,14),(228,8),(276,18),(288,56),(286,92),(306,84),(328,104),(322,136),(326,150),(316,170),(290,178),(282,174),(280,196),(294,244),(290,300),(268,380),(262,440),(268,480),(226,480),(204,452),(202,410),(214,392),(196,300),(184,250),(190,216),(152,176),(156,146),(186,116),(176,92)],
    hip=(240,238), foot=474, head_up=14, parts=dict(
    head=dict(p=[[(174,8),(292,8),(290,92),(268,106),(216,112),(184,112)]], at=(238,106)),
    armF=dict(p=[[(286,108),(290,84),(332,92),(330,172),(292,180),(280,150),(276,128)]], at=(280,126), rest=70),
    armB=dict(p=[[(188,110),(214,120),(212,148),(186,178),(232,202),(232,220),(194,220),(150,174),(158,138)]], at=(206,126), rest=-30),
    legB=dict(p=[[(180,246),(238,246),(238,330),(226,392),(232,448),(230,458),(200,458),(200,408),(212,384),(190,300)]], at=(218,246), rest=0),
    legF=dict(p=[[(238,246),(298,246),(288,310),(266,380),(264,440),(270,484),(224,484),(232,446),(226,392),(238,330)]], at=(260,246), rest=0)),
    z=['armB','legB','legF','torso','head','armF']),
 'sunlit_draw': dict(key='line', holes=[(253,420),(253,390),(250,440),(245,350),(247,362),(192,232),(190,222),(194,242),(283,232),(286,224),(284,242)], ground=[(24,182,214),(38,68,150),(6,128,190),(40,160,205),(255,226,80)], body=[(166,60),(200,52),(262,52),(300,70),(300,160),(290,172),(318,196),(346,222),(316,246),(284,284),(284,300),(308,380),(308,458),(188,458),(188,284),(164,248),(132,222),(160,196),(188,172),(166,160)],
    hip=(238,284), foot=470, head_up=58, feet=[(210,(150,94,52)),(282,(150,94,52))], parts=dict(
    head=dict(p=[[(160,48),(304,48),(304,164),(262,164),(246,172),(214,172),(160,164)]], at=(234,164)),
    armB=dict(p=[[(186,166),(212,176),(204,206),(168,222),(206,252),(212,274),(178,278),(128,224)]], at=(204,182), rest=-30),
    armF=dict(p=[[(292,166),(268,176),(274,206),(312,222),(276,252),(268,274),(304,278),(350,224)]], at=(276,182), rest=30),
    legB=dict(p=[[(186,284),(236,284),(236,476),(186,476)]], at=(214,288), rest=0),
    legF=dict(p=[[(237,284),(290,284),(312,380),(316,476),(237,476)]], at=(262,288), rest=4)),
    z=['legB','legF','torso','armB','head','armF']),
 'sequel_duck': dict(key='stage', body=[(196,126),(190,112),(204,110),(206,64),(286,62),(292,110),(306,114),(306,126),(296,136),(300,172),(326,186),(328,204),(296,222),(282,218),(284,250),(312,262),(320,310),(314,356),(290,384),(290,412),(328,424),(326,440),(262,440),(250,408),(232,408),(240,440),(190,448),(186,432),(198,420),(184,398),(186,370),(140,352),(114,318),(116,276),(138,266),(152,292),(190,254),(216,238),(214,196),(206,130)],
    hip=(238,372), foot=444, head_up=64, parts=dict(
    head=dict(p=[[(186,58),(310,58),(332,180),(332,212),(288,228),(288,246),(212,246),(206,130),(186,128)]], at=(246,242)),
    tail=dict(p=[[(108,262),(150,262),(152,300),(142,352),(108,330)]], at=(150,326)),
    armB=dict(p=[[(160,262),(206,240),(232,256),(238,300),(226,338),(186,352),(146,340),(142,304)]], at=(214,258), rest=-28),
    legB=dict(p=[[(178,396),(246,400),(246,452),(178,452)]], at=(214,392), rest=0),
    legF=dict(p=[[(247,396),(336,404),(336,446),(247,446)]], at=(270,392), rest=10)),
    copy=dict(armF=('armB', (290,268), True)), z=['tail','legB','legF','armB','torso','head','armF']),
 'medusa': dict(key='chroma', hip=(244,262), foot=452, head_up=28, parts=dict(
    head=dict(p=[[(140,20),(330,20),(330,172),(292,176),(276,138),(258,136),(252,146),(232,146),(222,134),(204,128),(192,172),(150,176)]], at=(242,142)),
    armB=dict(p=[[(184,132),(212,136),(210,190),(200,236),(202,264),(192,310),(164,310),(168,236),(180,190)]], at=(200,148), rest=-8),
    armF=dict(p=[[(298,132),(274,136),(276,190),(288,236),(288,264),(296,310),(318,310),(312,236),(300,190)]], at=(286,148), rest=8),
    legB=dict(p=[[(186,300),(238,300),(236,350),(218,410),(222,460),(178,460),(190,390)]], at=(216,292), rest=0),
    legF=dict(p=[[(239,320),(290,296),(280,350),(272,404),(306,436),(304,454),(244,446),(246,390)]], at=(262,292), rest=4)),
    z=['armB','legB','legF','torso','head','armF']),
 'raccoon': dict(key='chroma', hip=(238,346), foot=404, head_up=80, parts=dict(
    tail=dict(p=[[(300,372),(322,352),(340,346),(346,322),(392,322),(392,398),(300,398)]], at=(306,380)),
    head=dict(p=[[(138,74),(336,74),(336,196),(296,198),(240,206),(180,198),(138,190)]], at=(236,196)),
    armB=dict(p=[[(136,196),(176,206),(176,288),(170,352),(122,352),(126,286)]], at=(164,216), rest=-10),
    armF=dict(p=[[(296,200),(336,196),(346,286),(346,352),(304,350),(308,288),(300,240)]], at=(308,216), rest=10),
    legB=dict(p=[[(150,374),(216,374),(216,410),(150,410)]], at=(188,366), rest=0),
    legF=dict(p=[[(256,374),(304,374),(304,388),(322,392),(322,410),(256,410)]], at=(286,366), rest=0)),
    z=['tail','armB','legB','legF','torso','head','armF']),
 'second_tree': dict(key='chroma', hip=(238,330), foot=428, head_up=52, parts=dict(
    head=dict(p=[[(124,46),(352,46),(352,178),(312,188),(280,182),(276,216),(200,216),(196,182),(164,188),(124,178)]], at=(238,214)),
    armB=dict(p=[[(140,256),(160,262),(178,236),(198,250),(196,306),(200,372),(138,372)]], at=(184,252), rest=-12),
    armF=dict(p=[[(336,256),(316,262),(298,236),(280,250),(282,306),(276,372),(340,372)]], at=(294,252), rest=12),
    legB=dict(p=[[(176,346),(237,346),(234,434),(150,434),(154,402),(182,390)]], at=(210,336), rest=-4),
    legF=dict(p=[[(238,346),(300,346),(294,390),(322,402),(326,434),(244,434)]], at=(268,336), rest=4)),
    z=['armB','legB','legF','torso','head','armF']),
 'uncrowned': dict(key='chroma', hip=(238,300), foot=438, head_up=46, parts=dict(
    head=dict(p=[[(174,40),(300,40),(300,172),(262,180),(212,180),(174,172)]], at=(238,176)),
    tail=dict(p=[[(124,390),(124,330),(142,250),(150,328),(186,328),(186,384)],[(352,390),(352,330),(334,250),(326,328),(290,328),(290,384)]], at=(238,200)),
    armB=dict(p=[[(160,196),(190,206),(190,262),(188,330),(142,330),(140,244),(152,240)]], at=(178,212), rest=-10),
    armF=dict(p=[[(316,196),(286,206),(286,262),(288,330),(334,330),(336,244),(324,240)]], at=(298,212), rest=10),
    legB=dict(p=[[(174,324),(237,324),(234,444),(152,444),(166,384)]], at=(212,316), rest=0),
    legF=dict(p=[[(238,324),(302,324),(310,384),(324,444),(242,444)]], at=(264,316), rest=0)),
    z=['tail','armB','legB','legF','torso','head','armF']),
}

def load(src, name):
    c = CUT[name]; im = Image.open(f'{src}/{name}.png').convert('RGB').resize((480 * S, 480 * S), Image.LANCZOS); a = np.array(im).astype(int)
    lum = a.sum(2) / 3; r, g, b = a[..., 0], a[..., 1], a[..., 2]
    if c['key'] == 'chroma':
        edge = np.concatenate([a[:6].reshape(-1, 3), a[-6:].reshape(-1, 3), a[:, :6].reshape(-1, 3), a[:, -6:].reshape(-1, 3)]); bg = np.median(edge, 0)
        near = np.abs(a - bg).sum(2) < 52; lab, n = ndimage.label(near); big = ndimage.sum(near, lab, range(1, n + 1))
        out = np.zeros_like(near)
        for i, s in enumerate(big):
            if s > 400: out |= lab == i + 1
    else:
        if c['key'] == 'blue': wall = ~((b > r + 14) & (b > g + 6)); body = np.ones_like(wall)
        elif c['key'] == 'stage': wall = ~((b > r + 9) | ((r > b + 22) & (r < 196) & (g < 118))); body = poly(c['body'])
        else:
            body = poly(c['body']); wall = np.ones_like(body)
            for q in c['ground']: wall &= np.abs(a - np.array(q)).sum(2) > 74
        start = ~body; start[0] = start[-1] = True; start[:, 0] = start[:, -1] = True
        out = ndimage.binary_propagation(start, mask=~wall | ~body)
    if c['key'] == 'blue': out |= ndimage.binary_opening(~wall, iterations=2)                    # the sky between her arm and her leg
    for hx, hy in c.get('holes', []):       # ... and what is seen through the crook of an arm
        lab, n = ndimage.label(~wall & ~out); k = lab[int(hy * S), int(hx * S)]
        if k: out |= ndimage.binary_dilation(lab == k, iterations=2)
    m = ~out; lab, n = ndimage.label(m); sizes = ndimage.sum(m, lab, range(1, n + 1)); m = np.isin(lab, [i + 1 for i, q in enumerate(sizes) if q > 1500]); m = ndimage.binary_opening(m, iterations=2)
    rgba = np.dstack([a, np.where(m, 255, 0)]).astype(np.uint8)
    for x, col in c.get('feet', []):        # the picture ends at her ankles
        d = Image.fromarray(rgba); q = ImageDraw.Draw(d); q.rounded_rectangle([(x - 22) * S, 448 * S, (x + 30) * S, 470 * S], 8 * S, fill=(10, 8, 12, 255)); q.rounded_rectangle([(x - 16) * S, 451 * S, (x + 24) * S, 464 * S], 5 * S, fill=col + (255,)); rgba = np.array(d)
    return rgba

def parts_of(src, name):
    """{part: (rgba 960 x 960, pivot, rest)}, and where the hips and the ground are"""
    c = CUT[name]; rgba = load(src, name); left = rgba[..., 3] > 0; out = {}
    for k, d in c['parts'].items():
        m = np.zeros_like(left)
        for p in d['p']: m |= poly(p)
        m &= left; im = rgba.copy(); im[..., 3] = np.where(m, 255, 0); out[k] = (im, d['at'], d.get('rest', 0))
        cap = ndimage.binary_erosion(m, iterations=1); keep = np.zeros_like(m); yy, xx = np.mgrid[:m.shape[0], :m.shape[1]]
        keep = (xx - d['at'][0] * S) ** 2 + (yy - d['at'][1] * S) ** 2 < (11 * S) ** 2      # the joint is on both sides of the cut
        left &= ~(m & ~keep)
    im = rgba.copy(); lab, n = ndimage.label(left); sz = ndimage.sum(left, lab, range(1, n + 1)) if n else [0]
    for i, s in enumerate(sz):
        if s < 1200: left &= lab != i + 1
    im[..., 3] = np.where(left, 255, 0); out['torso'] = (im, c['hip'], 0)
    for k, (of, at, flip) in c.get('copy', {}).items():
        im, a0, rest = out[of]; im = im.copy()
        if flip: im = im[:, ::-1]; a0 = (479.5 - a0[0], a0[1]); rest = -rest
        sh = (round((at[0] - a0[0]) * S), round((at[1] - a0[1]) * S)); im = np.roll(im, sh, (1, 0)); out[k] = (im, at, rest)
    return dict(parts=out, z=c['z'], hip=c['hip'], foot=c['foot'], top=c['head_up'])
