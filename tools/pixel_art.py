"""What tools/make_portraits.py and tools/make_pictures.py share (M27-T7): the palette and a canvas of hard pixels."""
import re
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent


def _read_palette():
    """name -> (r, g, b) from data/visuals/palette.tres."""
    text = (ROOT / "data" / "visuals" / "palette.tres").read_text(encoding="utf-8")
    colors = {}
    for name, values in re.findall(r"^(\w+) = Color\(([^)]*)\)", text, re.M):
        colors[name] = tuple(round(float(v) * 255) for v in values.split(",")[:3])
    return colors


PALETTE = _read_palette()


def mix(a, b, share):
    """`share` of color b in color a."""
    return tuple(round(x + (y - x) * share) for x, y in zip(a, b))


class Canvas:
    """Draws without smooth edges. Colors are palette names. An empty pixel is see-through."""

    def __init__(self, width, height):
        self.width = width
        self.height = height
        self.image = Image.new("RGBA", (width, height))
        self.draw = ImageDraw.Draw(self.image)

    @staticmethod
    def _rgba(color):
        return (PALETTE[color] if isinstance(color, str) else color) + (255,)

    def poly(self, points, color):
        self.draw.polygon(points, fill=self._rgba(color))

    def oval(self, x0, y0, x1, y1, color):
        self.draw.ellipse([x0, y0, x1, y1], fill=self._rgba(color))

    def box(self, x0, y0, x1, y1, color):
        self.draw.rectangle([x0, y0, x1, y1], fill=self._rgba(color))

    def line(self, points, color, width=1):
        self.draw.line(points, fill=self._rgba(color), width=width)

    def dots(self, points, color):
        self.draw.point(points, fill=self._rgba(color))

    def both(self, shape, points, color, **options):
        """A line, poly or dots and its mirror image."""
        shape(points, color, **options)
        shape([(self.width - 1 - x, y) for x, y in points], color, **options)

    def on_ground(self, glow, shade_from=None):
        """The finished picture: the drawing with a dark outline, on a plain dark ground where the color `glow` runs down
        from it like wet ink. Right of the column `shade_from` everything but light colors is in shadow."""
        ground = PALETTE["menu_panel"]
        halo = mix(ground, PALETTE[glow], 0.22)
        drip = mix(ground, PALETTE[glow], 0.12)
        result = Image.new("RGB", (self.width, self.height), ground)
        out = result.load()
        ink = self.image.load()

        def solid(x, y):
            return 0 <= x < self.width and 0 <= y < self.height and ink[x, y][3] > 0

        near = [(dx, dy) for dx in range(-3, 4) for dy in range(-3, 4) if dx * dx + dy * dy <= 9]
        for x in range(self.width):
            length = 0  # of the streak still to run down this column
            for y in range(self.height):
                if solid(x, y):
                    color = ink[x, y][:3]
                    if shade_from is not None and x >= shade_from and max(color) < 200:
                        color = mix(color, PALETTE["menu_back"], 0.35)
                    out[x, y] = color
                    length = 3 + (x // 2 * 7919) % 11  # pairs of columns run equally far
                elif any(solid(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    out[x, y] = PALETTE["menu_back"]
                elif any(solid(x + dx, y + dy) for dx, dy in near):
                    out[x, y] = halo
                elif length > 0:
                    out[x, y] = drip
                    length -= 1
        return result


def write(path, image, force):
    """Saves the picture unless the file is there already: it may be camilo's. True when written."""
    if path.exists() and not force:
        return False
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path)
    return True
