#!/usr/bin/env python3
"""Airline wordmarks, tail emblems and the registration alphabet as signed distance textures (crisp through binoculars at any distance).
Value = 0.5 + distance / (height / 4). Fonts: Inter (OFL), Caladea (OFL), Carlito (OFL)."""
import os, math
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt as edt
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); OUT = ROOT + '/assets/aircraft'; SS = 4
I = '/usr/share/fonts/opentype/inter/'; X = '/usr/share/fonts/truetype/crosextra/'

def sdf(mask, H):
    m = np.asarray(mask) > 127; d = edt(m) - edt(~m); d = np.where(d > 0, d - .5, d + .5); im = Image.fromarray(d.astype('f4'), 'F')
    im = im.resize((im.width * H // im.height, H), Image.BOX); a = .5 + np.asarray(im) / (mask.height / 4.0); return (np.clip(a, 0, 1) * 255 + .5).astype('u1')

def word(code, runs, H=128, squeeze=1.0):
    """runs: (text, font file, size relative to height, tracking em, baseline)"""
    h = H * SS; parts = []; w = h * .16
    for text, font, size, track, base in runs:
        f = ImageFont.truetype(font, int(h * size))
        for ch in text: parts.append((ch, f, w, base)); w += f.getlength(ch) + track * h * size
        w += h * size * .16
    w += h * .10; im = Image.new('L', (int(w), h), 0); d = ImageDraw.Draw(im)
    for ch, f, x, base in parts: d.text((x, h * base), ch, font=f, fill=255, anchor='ls')
    if squeeze != 1: im = im.resize((int(im.width * squeeze), h), Image.LANCZOS)
    im = im.crop((0, 0, im.width // SS * SS, h)); a = sdf(im, H); Image.fromarray(a, 'L').save(f'{OUT}/title_{code}.png', optimize=True)

def bez(p0, p1, p2, p3, n=24): t = np.linspace(0, 1, n)[:, None]; p0, p1, p2, p3 = map(np.array, (p0, p1, p2, p3)); return (p0 * (1 - t) ** 3 + 3 * p1 * t * (1 - t) ** 2 + 3 * p2 * t * t * (1 - t) + p3 * t ** 3)
def shape(d, S, segs, fill=255):
    pts = np.vstack([bez(*s) if len(s) == 4 else np.array(s) for s in segs]) * S; d.polygon([tuple(p) for p in pts], fill=fill)
def ring(d, S, cx, cy, rx, ry, w, fill=255): d.ellipse([(cx - rx) * S, (cy - ry) * S, (cx + rx) * S, (cy + ry) * S], outline=fill, width=int(w * S))
def disc(d, S, cx, cy, r, fill=255): d.ellipse([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], fill=fill)

def emblem(code, draw, H=256):
    S = H * SS; ims = [Image.new('L', (S, S), 0) for _ in range(2)]; draw([ImageDraw.Draw(i) for i in ims], S, ims)
    ch = [sdf(i, H) if np.asarray(i).max() > 0 else np.zeros((H, H), 'u1') for i in ims]; Image.fromarray(np.dstack([ch[0], ch[1], np.zeros((H, H), 'u1')]), 'RGB').save(f'{OUT}/emblem_{code}.png', optimize=True)

# drawings are seen on the left side of the aircraft: the nose is to the left
def e_mba(d, S, im): # tilted globe with a rising arc
    a = Image.new('L', (S, S), 0); g = ImageDraw.Draw(a); r = .30
    ring(g, S, .5, .52, r, r, .030)
    for k in (.36, .74): ring(g, S, .5, .52, r * k, r, .022)
    g.line([(.5 * S, .22 * S), (.5 * S, .82 * S)], fill=255, width=int(.022 * S))
    for y, q in ((.52, 1), (.36, .84), (.68, .84)): g.line([((.5 - r * q) * S, y * S), ((.5 + r * q) * S, y * S)], fill=255, width=int(.020 * S))
    im[0].paste(a.rotate(-18, center=(.5 * S, .52 * S), resample=Image.BICUBIC)); b = Image.new('L', (S, S), 0); g = ImageDraw.Draw(b)
    shape(g, S, [[(.04, .70), (.25, .98), (.80, .92), (.95, .30)], [(.95, .30), (.86, .78), (.36, .92), (.04, .70)]]); im[1].paste(b)
def e_ntc(d, S, im): # breaking waves under the north star
    for k, (y, x) in enumerate(((.60, 0), (.76, .06), (.92, .12))):
        top = [(.06 + x * .4 + t * .88, y - .055 * math.sin((t * 2.0 + .1 * k) * 2 * math.pi)) for t in np.linspace(0, 1, 60)]; bot = [(a, b + .070 - .035 * abs(2 * (a - .5))) for a, b in top[::-1]]; d[0].polygon([(a * S, b * S) for a, b in top + bot], fill=255)
    c = (.5, .28); pts = []
    for i in range(8): r = (.24, .055)[i % 2]; a = i * math.pi / 4; pts.append(((c[0] + math.sin(a) * r * (1 if i % 4 else 1.05)) * S, (c[1] - math.cos(a) * r) * S))
    d[1].polygon(pts, fill=255)
def e_alb(d, S, im): # gliding albatross, long narrow wings
    shape(d[0], S, [[(.03, .50), (.10, .455), (.17, .45), (.25, .47)], [(.25, .47), (.34, .36), (.52, .22), (.97, .08)], [(.97, .08), (.74, .26), (.60, .38), (.52, .50)], [(.52, .50), (.62, .53), (.72, .565), (.86, .56)], [(.86, .56), (.76, .62), (.66, .635), (.55, .62)], [(.55, .62), (.60, .72), (.70, .84), (.82, .93)], [(.82, .93), (.62, .86), (.46, .74), (.38, .60)], [(.38, .60), (.27, .59), (.16, .56), (.03, .50)]])
def e_skl(d, S, im): # climbing lark
    shape(d[0], S, [[(.08, .30), (.17, .255), (.24, .26), (.31, .31)], [(.31, .31), (.42, .40), (.50, .30), (.60, .06)], [(.60, .06), (.72, .28), (.70, .44), (.62, .56)], [(.62, .56), (.74, .64), (.84, .78), (.92, .95)], [(.92, .95), (.80, .84), (.70, .80), (.60, .78)], [(.60, .78), (.42, .80), (.27, .66), (.22, .44)], [(.22, .44), (.20, .38), (.15, .33), (.08, .30)]])
    d[0].polygon([(p[0] * S, p[1] * S) for p in ((.44, .84), (.55, .85), (.66, .97), (.60, .99))], fill=255)
def e_vtx(d, S, im):
    for k, i in ((0, 0), (.24, 0)): d[i].polygon([(p[0] * S, (p[1] + k) * S) for p in ((.5, .10), (.93, .66), (.76, .66), (.5, .33), (.24, .66), (.07, .66))], fill=255)
    d[1].polygon([(p[0] * S, p[1] * S) for p in ((.5, .66), (.66, .87), (.34, .87))], fill=255)
def e_rdg(d, S, im):
    d[0].polygon([(p[0] * S, p[1] * S) for p in ((.02, .82), (.30, .36), (.40, .52), (.57, .20), (.98, .82))], fill=255)
    d[1].polygon([(p[0] * S, p[1] * S) for p in ((.57, .20), (.70, .40), (.635, .375), (.585, .44), (.54, .385), (.475, .385))], fill=255)
    d[1].polygon([(p[0] * S, p[1] * S) for p in ((.30, .36), (.352, .443), (.31, .43), (.275, .47), (.245, .452))], fill=255)
def e_hbl(d, S, im): # two interlocking links, tilted
    a = Image.new('L', (S, S), 0); g = ImageDraw.Draw(a); w = int(.085 * S)
    g.rounded_rectangle([.06 * S, .34 * S, .60 * S, .66 * S], radius=int(.16 * S), outline=255, width=w); g.rounded_rectangle([.40 * S, .34 * S, .94 * S, .66 * S], radius=int(.16 * S), outline=255, width=w)
    im[0].paste(a.rotate(28, resample=Image.BICUBIC))
def e_snt(d, S, im): disc(d[0], S, .5, .5, .27)
def e_pcr(d, S, im):
    d[0].polygon([(p[0] * S, p[1] * S) for p in ((.12, .72), (.06, .34), (.27, .52), (.36, .22), (.5, .47), (.64, .22), (.73, .52), (.94, .34), (.88, .72))], fill=255); d[0].rounded_rectangle([.12 * S, .77 * S, .88 * S, .86 * S], radius=int(.03 * S), fill=255)
    for x, y in ((.06, .30), (.36, .17), (.64, .17), (.94, .30)): disc(d[1], S, x * .94 + .03, y, .045)
def e_aur(d, S, im): # sunburst within a ring
    ring(d[0], S, .5, .5, .46, .46, .025)
    for i in range(16):
        a = i * math.pi / 8; r = .39 if i % 2 == 0 else .27; w = .10; d[0].polygon([((.5 + math.cos(a + s) * q) * S, (.5 + math.sin(a + s) * q) * S) for s, q in ((-w, .15), (0, r), (w, .15))], fill=255)
    disc(d[0], S, .5, .5, .15)
def e_nvc(d, S, im):
    d[0].polygon([(p[0] * S, p[1] * S) for p in ((.10, .86), (.26, .14), (.44, .14), (.62, .60), (.72, .14), (.92, .14), (.76, .86), (.58, .86), (.40, .40), (.30, .86))], fill=255)
def e_blw(d, S, im):
    shape(d[0], S, [[(.14, .74), (.26, .62), (.24, .22), (.50, .16)], [(.50, .16), (.76, .22), (.74, .62), (.86, .74)]]); disc(d[0], S, .5, .13, .055); d[0].rounded_rectangle([.10 * S, .73 * S, .90 * S, .79 * S], radius=int(.03 * S), fill=255); disc(d[0], S, .5, .86, .075)

def alphabet(H=64):
    """Registration glyphs side by side; each cell is one advance wide, so words are built by copying cells."""
    f = ImageFont.truetype(I + 'InterDisplay-SemiBold.otf', int(H * SS * .82)); chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-abcdefghijklmnopqrstuvwxyz .'; cells = []; adv = []
    for c in chars:
        w = max(8, int(round(f.getlength(c) / SS)) + 3); im = Image.new('L', (w * SS, H * SS), 0); ImageDraw.Draw(im).text(((w * SS - f.getlength(c)) / 2, H * SS * .79), c, font=f, fill=255, anchor='ls'); cells.append(sdf(im, H) if np.asarray(im).max() else np.zeros((H, w), 'u1')); adv.append(w)
    rows = [[], []]; meta = {}; half = len(chars) // 2 + 1; xs = [0, 0]
    for i, c in enumerate(chars): r = 0 if i < half else 1; meta[c] = [xs[r], r * H, adv[i]]; rows[r].append(cells[i]); xs[r] += adv[i]
    W = max(xs); A = np.zeros((2 * H, W), 'u1')
    for r in range(2): b = np.hstack(rows[r]); A[r * H:(r + 1) * H, :b.shape[1]] = b
    Image.fromarray(A, 'L').save(f'{OUT}/glyphs.png', optimize=True)
    with open(ROOT + '/aircraft/aircraft_glyphs.gd', 'w') as o: o.write('class_name AircraftGlyphs\nextends RefCounted\n## Generated by tools/make_aircraft_marks.py: x, y, advance of every glyph in assets/aircraft/glyphs.png\nconst H := %d\nconst G := {%s}\n' % (H, ', '.join('"%s": [%d, %d, %d]' % (c, *m) for c, m in meta.items())))

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    word('MBA', [('MERIDIAN', I + 'InterDisplay-SemiBold.otf', .70, .10, .76)])
    word('NTC', [('northcoast', I + 'InterDisplay-ExtraBold.otf', .80, -.035, .78)])
    word('ALB', [('Albatross', X + 'Caladea-BoldItalic.ttf', .86, .0, .77)])
    word('SKL', [('skylark', I + 'InterDisplay-BlackItalic.otf', .82, -.03, .74)])
    word('VTX', [('VERTEX', I + 'InterDisplay-Black.otf', .80, .0, .79), ('CARGO', I + 'InterDisplay-Medium.otf', .80, .02, .79)], squeeze=.84)
    word('RDG', [('Ridgeline', I + 'InterDisplay-Bold.otf', .78, -.01, .76), ('connect', I + 'InterDisplay-Medium.otf', .52, .0, .76)])
    word('HBL', [('harborlink', X + 'Carlito-Bold.ttf', .96, .015, .78)])
    word('SNT', [('Sunterra', I + 'InterDisplay-ExtraBoldItalic.otf', .80, -.02, .78)])
    word('PCR', [('PACIFIC CROWN', X + 'Caladea-Bold.ttf', .74, .09, .77)])
    word('AUR', [('AURELIA', X + 'Caladea-Regular.ttf', .80, .20, .79)])
    word('NVC', [('NOVUS', I + 'InterDisplay-BlackItalic.otf', .84, .01, .80), ('AIR FREIGHT', I + 'InterDisplay-SemiBoldItalic.otf', .40, .04, .80)])
    word('BLW', [('bellwether', I + 'InterDisplay-Bold.otf', .82, -.02, .79)])
    for c, f in dict(MBA=e_mba, NTC=e_ntc, ALB=e_alb, SKL=e_skl, VTX=e_vtx, RDG=e_rdg, HBL=e_hbl, SNT=e_snt, PCR=e_pcr, AUR=e_aur, NVC=e_nvc, BLW=e_blw).items(): emblem(c, f)
    alphabet()
