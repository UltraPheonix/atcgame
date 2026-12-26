"""App icon: a tower cab at dusk over a runway. Rendered 4x and downsampled."""
from PIL import Image, ImageDraw, ImageFilter
import sys
S = 4096; k = S / 1024
def P(*a): return [(x * k, y * k) for x, y in a]
bg = Image.new('RGB', (S, S)); d = ImageDraw.Draw(bg)
stops = [(0, (14, 32, 56)), (.42, (52, 92, 122)), (.62, (232, 158, 96)), (.70, (250, 200, 132)), (.701, (20, 34, 46)), (1, (9, 17, 26))]
for y in range(S):
    t = y / S
    for (a, ca), (b, cb) in zip(stops, stops[1:]):
        if a <= t <= b:
            u = (t - a) / (b - a + 1e-9); d.line([(0, y), (S, y)], fill=tuple(int(p + (q - p) * u) for p, q in zip(ca, cb))); break
d.polygon(P((0, 700), (150, 640), (300, 690), (470, 655), (640, 695), (800, 630), (1024, 690), (1024, 720), (0, 720)), fill=(30, 48, 62))
d.polygon(P((700, 717), (760, 717), (1010, 1024), (560, 1024)), fill=(38, 50, 60))
for i in range(6):
    t0, t1 = (i / 6) ** 1.8, ((i + .5) / 6) ** 1.8
    y0, y1 = 722 + 300 * t0, 722 + 300 * t1; w0, w1 = 1.5 + 9 * t0, 1.5 + 9 * t1; x0, x1 = 731 + 54 * t0, 731 + 54 * t1
    d.polygon(P((x0 - w0, y0), (x0 + w0, y0), (x1 + w1, y1), (x1 - w1, y1)), fill=(224, 232, 236))
glow = Image.new('RGB', (S, S)); g = ImageDraw.Draw(glow)
for i in range(9):
    t = (i / 8) ** 1.8; r = (2.5 + 7 * t) * k
    for x in (700 - 140 * t, 760 + 250 * t):
        y = 717 + 307 * t; g.ellipse([x * k - r, y * k - r, x * k + r, y * k + r], fill=(255, 214, 140))
g.polygon(P((236, 372), (604, 372), (640, 262), (200, 262)), fill=(255, 190, 110))
d.polygon(P((372, 1024), (386, 470), (454, 470), (468, 1024)), fill=(13, 22, 31)); d.polygon(P((440, 1024), (430, 470), (454, 470), (468, 1024)), fill=(30, 44, 56))
d.polygon(P((276, 470), (564, 470), (606, 384), (234, 384)), fill=(16, 27, 37)); d.polygon(P((228, 388), (612, 388), (614, 368), (226, 368)), fill=(44, 62, 76))
d.polygon(P((236, 370), (604, 370), (640, 260), (200, 260)), fill=(255, 205, 132))
d.polygon(P((236, 370), (604, 370), (611, 348), (229, 348)), fill=(20, 32, 43))
for a, b in ((236, 200), (328, 310), (420, 420), (512, 530), (604, 640)): d.line(P((a, 370), (b, 260)), fill=(14, 24, 33), width=int(11 * k))
d.polygon(P((178, 264), (662, 264), (634, 226), (206, 226)), fill=(17, 28, 38)); d.rectangle([406 * k, 150 * k, 434 * k, 228 * k], fill=(17, 28, 38)); d.rectangle([414 * k, 92 * k, 426 * k, 160 * k], fill=(17, 28, 38))
g.ellipse([400 * k, 82 * k, 440 * k, 122 * k], fill=(255, 90, 70)); d.ellipse([409 * k, 88 * k, 431 * k, 110 * k], fill=(255, 120, 96))
from PIL import ImageChops
im = ImageChops.add(bg, glow.resize((1024, 1024), Image.LANCZOS).filter(ImageFilter.GaussianBlur(16)).resize((S, S)).point(lambda v: int(v * .75)))
lights = ImageDraw.Draw(im)
im = im.resize((1024, 1024), Image.LANCZOS)
m = Image.new('L', (S, S)); ImageDraw.Draw(m).rounded_rectangle([100 * k, 100 * k, 924 * k, 924 * k], 185 * k, fill=255); m = m.resize((1024, 1024), Image.LANCZOS)
out = Image.new('RGBA', (1024, 1024)); out.paste(im.resize((824, 824), Image.LANCZOS), (100, 100)); out.putalpha(m); out.save(sys.argv[1])
