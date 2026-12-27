"""Zeichnet die eigenen Markersymbole (weiss, im Spiel eingefaerbt; Umriss bleibt dunkel).
Aufruf: python tools/marker.py   -> schreibt img/*.tga (32 Bit, unkomprimiert)."""
import math, os, struct
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "img")
S = 8  # Ueberabtastung
DARK = (16, 14, 12, 255)
WHITE = (255, 255, 255, 255)

def new(n): 
    im = Image.new("RGBA", (n * S, n * S), (0, 0, 0, 0))
    return im, ImageDraw.Draw(im)

def disc(d, n, r, col):
    c = n * S / 2
    d.ellipse([c - r * S, c - r * S, c + r * S, c + r * S], fill=col)

def save(im, n, name):
    # vormultipliziert verkleinern, sonst bekommen die Raender Saeume
    im = im.convert("RGBa").resize((n, n), Image.LANCZOS).convert("RGBA")
    px = im.load()
    raw = bytearray()
    for y in range(n - 1, -1, -1):
        for x in range(n):
            r, g, b, a = px[x, y]
            if a == 0: r = g = b = 16
            raw += bytes((b, g, r, a))
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, n, n, 32, 8)
    with open(os.path.join(OUT, name + ".tga"), "wb") as f:
        f.write(head + raw)

# Fundort: volle Scheibe mit dunklem Rand
im, d = new(32); disc(d, 32, 14, DARK); disc(d, 32, 10.5, WHITE); save(im, 32, "node")
# Fundort, ausgeschnitten: Ring, Mitte frei
im, d = new(32); disc(d, 32, 15, DARK); disc(d, 32, 13, WHITE); disc(d, 32, 9, DARK); disc(d, 32, 7.5, (0, 0, 0, 0)); save(im, 32, "nodecut")
# Farbring um Sammelsymbole
im, d = new(64); disc(d, 64, 31, DARK); disc(d, 64, 28.5, WHITE); disc(d, 64, 23.5, DARK); disc(d, 64, 21.5, (0, 0, 0, 0)); save(im, 64, "ring")
# Pfeilziel: Ring mit vier Luecken
im, d = new(64); disc(d, 64, 31, DARK); disc(d, 64, 29, WHITE); disc(d, 64, 24.5, DARK); disc(d, 64, 22.5, (0, 0, 0, 0))
c = 32 * S; g = 6 * S
for box in ([c - g, 0, c + g, 64 * S], [0, c - g, 64 * S, c + g]):
    d.rectangle(box, fill=(0, 0, 0, 0))
save(im, 64, "target")
# Wegpunkt
im, d = new(16); disc(d, 16, 6.5, DARK); disc(d, 16, 4.5, WHITE); save(im, 16, "route")
# Pfeil fuer die Tracker-Zeile
def tri(d, pts, col): d.polygon([(x * S, y * S) for x, y in pts], fill=col)
im, d = new(32); tri(d, [(5, 2), (29, 16), (5, 30), (11, 16)], DARK); tri(d, [(9, 8), (24, 16), (9, 24), (13, 16)], WHITE); save(im, 32, "tracker_arrow")
