# Packt alle Waren-Bilder (icons/*.png) in ein Atlas-Bild + JSON mit den Rechtecken
import json, glob, os, sys
from PIL import Image
src, out_png, out_json = sys.argv[1], sys.argv[2], sys.argv[3]
fs = sorted(glob.glob(os.path.join(src, '*.png')))
ims = [(os.path.basename(f)[:-4], Image.open(f).convert('RGBA')) for f in fs]
W = 512; x = y = rowh = 0; rects = {}
for n, im in sorted(ims, key=lambda t: -t[1].height):
    if x + im.width + 2 > W:
        x = 0; y += rowh + 2; rowh = 0
    rects[n] = [x + 1, y + 1, im.width, im.height]
    x += im.width + 2; rowh = max(rowh, im.height)
H = y + rowh + 2
atlas = Image.new('RGBA', (W, H), (0, 0, 0, 0))
for n, im in ims:
    r = rects[n]; atlas.paste(im, (r[0], r[1]))
atlas.save(out_png)
json.dump(rects, open(out_json, 'w'), indent=0)
print(len(rects), W, H)
