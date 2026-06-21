from collections import deque
from pathlib import Path

from PIL import Image


root = Path(__file__).resolve().parents[1]
path = root / "app_icon.png"
image = Image.open(path).convert("RGBA")
pixels = image.load()
width, height = image.size
queue = deque()
visited = set()


def add(x: int, y: int) -> None:
    if (x, y) in visited:
        return
    red, green, blue, _ = pixels[x, y]
    if max(red, green, blue) < 72:
        visited.add((x, y))
        queue.append((x, y))


for x in range(width):
    add(x, 0)
    add(x, height - 1)
for y in range(height):
    add(0, y)
    add(width - 1, y)

while queue:
    x, y = queue.popleft()
    red, green, blue, _ = pixels[x, y]
    pixels[x, y] = (red, green, blue, 0)
    if x:
        add(x - 1, y)
    if x + 1 < width:
        add(x + 1, y)
    if y:
        add(x, y - 1)
    if y + 1 < height:
        add(x, y + 1)

image.save(path, "PNG", optimize=True)
print(f"{path}: {width}x{height}, transparent outer pixels={len(visited)}")
