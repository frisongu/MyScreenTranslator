#!/usr/bin/env python3
"""Generate a clean, opaque 1024x1024 RGB app icon PNG for My Screen Translator."""
import math
import os
import struct
import zlib

SIZE = 1024


def lerp(a: float, b: float, t: float) -> float:
    return a + (b - a) * t


def clamp(v: float, lo: float = 0.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def sd_rounded_box(px: float, py: float, cx: float, cy: float, hw: float, hh: float, r: float) -> float:
    dx = abs(px - cx) - hw + r
    dy = abs(py - cy) - hh + r
    return math.hypot(max(dx, 0.0), max(dy, 0.0)) + min(max(dx, dy), 0.0) - r


def sd_segment(px: float, py: float, ax: float, ay: float, bx: float, by: float) -> float:
    pax, pay = px - ax, py - ay
    bax, bay = bx - ax, by - ay
    denom = bax * bax + bay * bay
    h = clamp((pax * bax + pay * bay) / denom) if denom > 0 else 0.0
    return math.hypot(pax - bax * h, pay - bay * h)


def sd_triangle(px: float, py: float, ax: float, ay: float, bx: float, by: float, cx: float, cy: float) -> float:
    e0x, e0y = bx - ax, by - ay
    e1x, e1y = cx - bx, cy - by
    e2x, e2y = ax - cx, ay - cy
    v0x, v0y = px - ax, py - ay
    v1x, v1y = px - bx, py - by
    v2x, v2y = px - cx, py - cy
    pq0 = clamp((v0x * e0x + v0y * e0y) / (e0x * e0x + e0y * e0y))
    pq1 = clamp((v1x * e1x + v1y * e1y) / (e1x * e1x + e1y * e1y))
    pq2 = clamp((v2x * e2x + v2y * e2y) / (e2x * e2x + e2y * e2y))
    s = 1.0 if (e0x * e2y - e0y * e2x) >= 0 else -1.0
    d0 = math.hypot(v0x - e0x * pq0, v0y - e0y * pq0)
    d1 = math.hypot(v1x - e1x * pq1, v1y - e1y * pq1)
    d2 = math.hypot(v2x - e2x * pq2, v2y - e2y * pq2)
    s0 = s * (v0x * e0y - v0y * e0x)
    s1 = s * (v1x * e1y - v1y * e1x)
    s2 = s * (v2x * e2y - v2y * e2x)
    d = min(d0, d1, d2)
    sgn = -1.0 if min(s0, s1, s2) > 0 else 1.0
    return sgn * d


def blend(bg, fg, alpha: float):
    a = clamp(alpha)
    return (
        bg[0] * (1.0 - a) + fg[0] * a,
        bg[1] * (1.0 - a) + fg[1] * a,
        bg[2] * (1.0 - a) + fg[2] * a,
    )


def render_icon() -> bytes:
    rows = bytearray()
    for y in range(SIZE):
        rows.append(0)  # PNG filter type None
        ny = y / (SIZE - 1)
        for x in range(SIZE):
            nx = x / (SIZE - 1)
            # Rich indigo -> violet -> electric blue diagonal gradient
            t = clamp(nx * 0.55 + ny * 0.55)
            r = lerp(38, 92, t)
            g = lerp(52, 108, t)
            b = lerp(168, 250, t)

            # Soft glowing highlight in top-left
            glow = math.exp(-((nx - 0.25) ** 2 + (ny - 0.22) ** 2) * 5.0)
            r = lerp(r, 118, glow * 0.45)
            g = lerp(g, 198, glow * 0.45)
            b = lerp(b, 255, glow * 0.45)

            # Soft magenta accent in bottom-right
            glow2 = math.exp(-((nx - 0.82) ** 2 + (ny - 0.82) ** 2) * 6.0)
            r = lerp(r, 165, glow2 * 0.4)
            g = lerp(g, 92, glow2 * 0.35)
            b = lerp(b, 250, glow2 * 0.35)

            col = (r, g, b)

            # Back speech bubble ("A" / English hint, translucent indigo-white)
            back_box = sd_rounded_box(x, y, 360, 370, 200, 150, 62)
            back_tail = sd_triangle(x, y, 235, 500, 310, 500, 205, 595)
            d_back = min(back_box, back_tail)
            shadow_back = sd_rounded_box(x, y + 16, 360, 370, 200, 150, 62)
            col = blend(col, (14, 18, 56), (1.0 - smoothstep(-6.0, 42.0, shadow_back)) * 0.28)
            col = blend(col, (226, 234, 255), (1.0 - smoothstep(-1.5, 1.5, d_back)) * 0.34)

            # Front speech bubble (crisp white comic bubble with tail)
            front_box = sd_rounded_box(x, y, 575, 565, 245, 178, 74)
            front_tail = sd_triangle(x, y, 665, 725, 755, 720, 795, 830)
            d_front = min(front_box, front_tail)

            # Soft drop shadow under front bubble
            d_fshadow = min(
                sd_rounded_box(x, y - 20, 575, 565, 245, 178, 74),
                sd_triangle(x, y - 20, 665, 725, 755, 720, 795, 830),
            )
            col = blend(col, (16, 22, 68), (1.0 - smoothstep(-8.0, 52.0, d_fshadow)) * 0.38)
            col = blend(col, (255, 255, 255), 1.0 - smoothstep(-1.5, 1.5, d_front))

            # Crisp white "A" glyph on back bubble (clearly visible top-left)
            a_left = sd_segment(x, y, 255, 425, 295, 310)
            a_right = sd_segment(x, y, 295, 310, 335, 425)
            a_mid = sd_segment(x, y, 270, 388, 320, 388)
            d_a = min(a_left, a_right, a_mid) - 13.0
            col = blend(col, (255, 255, 255), (1.0 - smoothstep(-1.5, 1.5, d_a)) * 0.96)

            # Stylish comic "vi" inside front bubble
            v1 = sd_segment(x, y, 455, 490, 515, 635)
            v2 = sd_segment(x, y, 515, 635, 575, 490)
            i1 = sd_segment(x, y, 635, 490, 635, 635)
            d_vi = min(v1, v2, i1) - 19.0
            vi_grad = clamp((x - 430) / 260.0)
            vi_color = (lerp(62, 138, vi_grad), lerp(90, 74, vi_grad), lerp(235, 245, vi_grad))
            col = blend(col, vi_color, 1.0 - smoothstep(-1.5, 1.5, d_vi))

            # Arrow & pink accent dot
            s1 = sd_segment(x, y, 700, 485, 735, 520)
            s2 = sd_segment(x, y, 735, 520, 700, 555)
            s_circ = math.hypot(x - 635, y - 447) - 13.0
            col = blend(col, (56, 189, 248), (1.0 - smoothstep(-1.5, 1.5, min(s1 - 11.0, s2 - 11.0))))
            col = blend(col, (244, 114, 182), (1.0 - smoothstep(-1.5, 1.5, s_circ)))

            # Corner viewfinder frame brackets (screen capture motif)
            corner_color = (255, 255, 255)
            thick = 14.0
            d_corners = min(
                sd_segment(x, y, 135, 135, 235, 135),
                sd_segment(x, y, 135, 135, 135, 235),
                sd_segment(x, y, 889, 135, 789, 135),
                sd_segment(x, y, 889, 135, 889, 235),
                sd_segment(x, y, 135, 889, 235, 889),
                sd_segment(x, y, 135, 889, 135, 789),
                sd_segment(x, y, 889, 889, 789, 889),
                sd_segment(x, y, 889, 889, 889, 789),
            ) - thick
            col = blend(col, corner_color, (1.0 - smoothstep(-1.5, 1.5, d_corners)) * 0.72)

            rows.append(int(clamp(col[0], 0, 255)))
            rows.append(int(clamp(col[1], 0, 255)))
            rows.append(int(clamp(col[2], 0, 255)))

    raw = zlib.compress(bytes(rows), level=6)

    def chunk(ctype: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + ctype + data + struct.pack(">I", zlib.crc32(ctype + data) & 0xFFFFFFFF)

    ihdr = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", raw) + chunk(b"IEND", b"")


def main():
    out_dir = os.path.join(
        os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
        "MyScreenTranslator", "App", "Assets.xcassets", "AppIcon.appiconset",
    )
    os.makedirs(out_dir, exist_ok=True)
    out_path = os.path.join(out_dir, "AppIcon-1024.png")
    png_bytes = render_icon()
    with open(out_path, "wb") as f:
        f.write(png_bytes)
    print(f"Generated {out_path} ({len(png_bytes)} bytes)")


if __name__ == "__main__":
    main()
