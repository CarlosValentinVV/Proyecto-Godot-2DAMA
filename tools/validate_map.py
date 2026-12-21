"""Valida el mapa de scripts/level/level_data.gd.

Uso (desde la raíz del proyecto):  python tools/validate_map.py

Comprueba: filas de igual longitud, existencia de P/K/D/E, que la tarjeta se alcanza
con la puerta cerrada, que el montacargas SOLO se alcanza con la puerta abierta, y que
los puntos de patrulla, las cámaras y las cajas de munición están bien colocados. Sale con código 1 si falla.
"""
import re
import sys
from collections import deque
from pathlib import Path

SRC = Path(__file__).resolve().parent.parent / "scripts" / "level" / "level_data.gd"
text = SRC.read_text(encoding="utf-8")

map_block = re.search(r"const MAP := \[(.*?)\n\]", text, re.S).group(1)
rows = re.findall(r'"([^"]+)"', map_block)
W, H = len(rows[0]), len(rows)
errors = []
for i, r in enumerate(rows):
    if len(r) != W:
        errors.append(f"fila {i} mide {len(r)} (esperado {W})")

SOLID = set("#cCTMDL")  # intransitable (L = foso: letal para el jugador)


def find(ch):
    return [(x, y) for y, r in enumerate(rows) for x, c in enumerate(r) if c == ch]


def bfs(start, door_open):
    solid = SOLID - ({"D"} if door_open else set())
    seen = {start}
    q = deque([start])
    while q:
        x, y = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (x + dx, y + dy)
            if 0 <= n[0] < W and 0 <= n[1] < H and n not in seen and rows[n[1]][n[0]] not in solid:
                seen.add(n)
                q.append(n)
    return seen


for ch in "PKDE":
    if not find(ch):
        errors.append(f"falta el carácter {ch}")
if not errors:
    P = find("P")[0]
    closed, opened = bfs(P, False), bfs(P, True)
    if find("K")[0] not in closed:
        errors.append("la tarjeta K no se alcanza con la puerta cerrada")
    if any(e in closed for e in find("E")):
        errors.append("el montacargas E se alcanza sin abrir la puerta")
    if not all(e in opened for e in find("E")):
        errors.append("el montacargas E no se alcanza ni con la puerta abierta")
    guards_block = re.search(r"const GUARDS := \[(.*?)\n\]", text, re.S).group(1)
    for line in guards_block.splitlines():
        for x, y in re.findall(r"Vector2i\((\d+),\s*(\d+)\)", line):
            c = (int(x), int(y))
            if rows[c[1]][c[0]] in SOLID or c not in opened:
                errors.append(f"punto de patrulla {c} en '{rows[c[1]][c[0]]}' o inalcanzable")
    cams_block = re.search(r"const CAMERAS := \[(.*?)\n\]", text, re.S).group(1)
    for x, y in re.findall(r"Vector2i\((\d+),\s*(\d+)\)", cams_block):
        if rows[int(y)][int(x)] != "#":
            errors.append(f"la cámara en ({x}, {y}) no está sobre un muro")
    ammo_block = re.search(r"const AMMO_PICKUPS := \[(.*?)\n\]", text, re.S)
    if ammo_block:
        for x, y in re.findall(r"Vector2i\((\d+),\s*(\d+)\)", ammo_block.group(1)):
            c = (int(x), int(y))
            if rows[c[1]][c[0]] in SOLID or c not in opened:
                errors.append(f"caja de munición {c} en '{rows[c[1]][c[0]]}' o inalcanzable")

print(f"Mapa {W}x{H}")
if errors:
    print("ERRORES:")
    for e in errors:
        print("  -", e)
    sys.exit(1)
print("Mapa correcto")
