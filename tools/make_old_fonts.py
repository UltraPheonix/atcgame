#!/usr/bin/env python3
"""The blocky letters of the old computers in the small tower (small/old_kit.gd): bitmap fonts of the X Window System turned into BMFont files for Godot.
   python3 tools/make_old_fonts.py      needs the Debian packages xfonts-75dpi and xfonts-base. Licence: assets/fonts/old/LICENSE.txt"""
import gzip, io, os
from PIL import Image, PcfFontFile
SRC = '/usr/share/fonts/X11/'; OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'fonts', 'old')
FONTS = {'sans10': '75dpi/helvR10', 'sans12': '75dpi/helvR12', 'sans12b': '75dpi/helvB12', 'sans14b': '75dpi/helvB14', 'sans18b': '75dpi/helvB18', 'sans24b': '75dpi/helvB24',
         'mono13': 'misc/8x13', 'mono13b': 'misc/8x13B', 'mono15': 'misc/9x15', 'mono15b': 'misc/9x15B'}
CHARS = [c for c in range(32, 256) if c < 127 or c > 160]

def make(name, path):
    f = PcfFontFile.PcfFontFile(io.BytesIO(gzip.open(SRC + path + '-ISO8859-1.pcf.gz').read()))
    got = {c: f.glyph[c] for c in CHARS if f.glyph[c]}
    up = max(-g[1][1] for g in got.values()); down = max(g[1][3] for g in got.values()); W = 256; x = y = 1; row = 0; put = {}
    for c, (adv, dst, src, im) in got.items():
        w, h = im.size
        if x + w + 1 > W: x = 1; y += row + 1; row = 0
        put[c] = (x, y, w, h); x += w + 1; row = max(row, h)
    H = y + row + 1; sheet = Image.new('LA', (W, H), (255, 0))
    for c, (px, py, w, h) in put.items():
        a = got[c][3].convert('L'); sheet.paste(Image.merge('LA', (Image.new('L', a.size, 255), a.point(lambda v: 255 if v else 0))), (px, py))
    sheet.convert('RGBA').save(os.path.join(OUT, name + '.png'))
    o = ['info face="%s" size=%d bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=0 aa=1 padding=0,0,0,0 spacing=1,1 outline=0' % (name, up + down),
         'common lineHeight=%d base=%d scaleW=%d scaleH=%d pages=1 packed=0 alphaChnl=0 redChnl=0 greenChnl=0 blueChnl=0' % (up + down, up, W, H), 'page id=0 file="%s.png"' % name, 'chars count=%d' % len(put)]
    for c, (px, py, w, h) in put.items():
        adv, dst = got[c][0][0], got[c][1]
        o.append('char id=%d x=%d y=%d width=%d height=%d xoffset=%d yoffset=%d xadvance=%d page=0 chnl=15' % (c, px, py, w, h, dst[0], up + dst[1], adv))
    open(os.path.join(OUT, name + '.fnt'), 'w').write('\n'.join(o) + '\n'); print(name, 'height', up + down, 'base', up, 'sheet', W, 'x', H, 'letters', len(put))

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for n, p in FONTS.items(): make(n, p)
