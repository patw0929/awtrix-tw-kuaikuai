#!/usr/bin/env python3
"""模擬時鐘畫面，輸出預覽圖（不需要 Pillow）。

python3 scripts/preview.py --check          只列出會畫的場景
python3 scripts/preview.py --out 檔名.png   寫出預覽（檔案已存在就停下，不覆寫）

包裝圖與配色直接從 app/kuaikuai.src.be 讀，和時鐘上的一致；
英數小字是用近似的 3x5 字型模擬，實機以韌體的 small 字型為準。
"""
import ast
import os
import re
import struct
import sys
import zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "app", "kuaikuai.src.be")
FONT = os.path.join(ROOT, "assets", "cjk_font.bin")
W, H, TX, TW = 52, 16, 17, 35
GREEN, GOLD, RED, ORANGE, GRAY = 0x3CFF5A, 0xFFD23C, 0xFF3A3A, 0xFF8A00, 0x7A7A7A
ECG = [0, 0, 0, 0, 0, 0, -1, 0, 0, 1, -4, 2, 0, 0, 0, -1, -1, 0, 0, 0]
BUG = [[".R.R.", "RRRRR", "R.R.R"], [".R.R.", "RRRRR", ".R.R."]]
SMALL = {  # 3x5 approximation of the firmware small font
    "0": "111101101101111", "1": "010110010010111", "2": "111001111100111", "3": "111001111001111",
    "4": "101101111001001", "5": "111100111001111", "6": "111100111101111", "7": "111001010010010",
    "8": "111101111101111", "9": "111101111001111", "O": "111101101101111", "K": "101101110101101",
    "x": "000101010101000",
    "B": "110101110101110", "U": "101101101101111", "G": "111100101101111", "+": "000010111010000", "-": "000000111000000",
}

src = open(SRC, encoding="utf-8").read()
BAG = re.findall(r'"([.A-Z]{16})"', src.split("var BAG")[1].split("]")[0])


_pb = re.search(r"var PAL\s*=\s*\{(.*?)\}", src, re.S).group(1)
PAL = {k: int(v, 16) for k, v in re.findall(r'"(\w)":\s*0x([0-9A-Fa-f]{6})', _pb)}


def grey(c):
    l = max(((c >> 16 & 255) * 30 + (c >> 8 & 255) * 59 + (c & 255) * 11) // 100 * 60 // 100, 0x18)
    return l * 0x010101
_font = open(FONT, "rb").read()
GLYPHS = {int.from_bytes(_font[i:i + 2], "big"): _font[i + 2:i + 9] for i in range(0, len(_font), 9)}


def mix(c1, c2, a):
    ch = lambda c, s: (c >> s) & 0xFF
    return sum(((ch(c1, s) * (255 - a) + ch(c2, s) * a) // 255) << s for s in (16, 8, 0))


class Screen:
    def __init__(self):
        self.px = [[0] * W for _ in range(H)]

    def pixel(self, x, y, c):
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = c

    def small(self, x, base, s, c):
        for ch in s:
            g = SMALL[ch]
            for i, b in enumerate(g):
                if b == "1":
                    self.pixel(x + i % 3, base - 4 + i // 3, c)
            x += 4
        return len(s) * 4 - 1

    def line(self, s, x, y, c, kc=None, ytop=0, ybot=16):
        for ch in s:
            g = GLYPHS.get(ord(ch), bytes([0x7E, 0x42, 0x42, 0x42, 0x42, 0x7E, 0]))
            col = kc if (kc and ch == "乖") else c
            for r in range(7):
                for k in range(8):
                    if g[r] & (0x80 >> k) and ytop <= y + r < ybot and x + k >= TX:
                        self.pixel(x + k, y + r, col)
            x += 9
        return x - 1

    def bag(self, old=False, blink=False, zap=False, look=0, glow=0, oy=0):
        col = lambda k: PAL[k] if (not old or k == "E") else grey(PAL[k])
        skin = col("S") if "S" in PAL else col("G")
        eyes, mouth = [], []
        for y, row in enumerate(BAG):
            for x, k in enumerate(row):
                if k == ".":
                    continue
                if k in "EM":
                    (eyes if k == "E" else mouth).append((x, y, col(k)))
                    self.pixel(x, y + oy, skin)
                    continue
                c = col(k)
                if k == "K" and glow:
                    c = mix(c, 0x2EE05A, glow)
                self.pixel(x, y + oy, c)
        top = min(y for _, y, _ in eyes)
        for x, y, c in eyes:
            if (blink or old) and y == top:
                continue
            self.pixel(x + (0 if old else look), y + oy, GREEN if zap else c)
        xs = [x for x, _, _ in mouth]
        for x, y, c in mouth:
            self.pixel(x, y + oy + (1 if old and x in (min(xs), max(xs)) else 0), c)

    def bug(self, x, y, f=0):
        for r in range(3):
            for k in range(5):
                if BUG[f][r][k] == "R":
                    self.pixel(x + k, y + r, 0xFF8080 if r == 0 else RED)

    def ecg(self, head, old=False):
        py = None
        for i in range(24):
            a = 255 - ((head - i) % 24) * 255 // 24
            y = 13 + (0 if old else ECG[i % 20])
            c = mix(0, 0x803030 if old else GREEN, a)
            for yy in (range(min(py, y), max(py, y) + 1) if py is not None else [y]):
                self.pixel(TX + i, yy, c)
            py = y

    def phrase(self, s, ink=0xFFFFFF, kc=GREEN):
        w = len(s) * 9 - 1
        x0 = TX + (TW - w) // 2 if w < TW else TX
        self.line(s, x0, 0, ink, kc, 0, 8)


def twinkle(sc):
    sc.pixel(0, 1, 0xFFF2A0)
    sc.pixel(15, 14, 0x9A9060)


def scenes():
    out = []

    s = Screen(); twinkle(s); s.bag(glow=60); s.phrase("設備乖乖"); s.ecg(14); s.small(52 - 7, 15, "OK", GREEN)
    out.append(("平常：造句＋心跳 OK", s))

    s = Screen(); s.bag(look=1); s.phrase("上線乖乖"); s.bug(38, 11, 1)
    out.append(("Bug 爬進來，乖乖盯著牠", s))

    s = Screen(); s.bag(zap=True, look=1); s.phrase("上線乖乖")
    for x in range(16, 31):
        s.pixel(x, 5 + 7 * (x - 16) // 14, GREEN)
    s.bug(30, 11)
    out.append(("雷射眼：抓到 Bug", s))

    s = Screen(); s.bag(); s.phrase("部署乖乖"); s.bug(TX + 1, 11)
    for d in range(7):
        s.pixel(TX + d, 9 + d, 0xFFFFFF)
    s.small(TX + 9, 15, "x3", 0xFFFFFF); s.small(52 - 11, 15, "BUG", GRAY)
    out.append(("已擋下幾隻 Bug", s))

    s = Screen()
    for i, (dx, dy) in enumerate([(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)]):
        if i % 2 == 0:
            for r in range(3, 12):
                s.pixel(8 + dx * (r + 4), 8 + dy * r, mix(0, GOLD, 255 * (16 - r) // 16))
    s.bag(oy=-2); s.phrase("設備乖乖", 0xFFE88A, 0xFFE88A)
    s.line("拜拜", TX, 9, GOLD, None, 9, 16); s.small(TX + 19, 15, "+1", GOLD)
    out.append(("按旋鈕：拜拜，金光＋包裝跳一下", s))

    s = Screen(); s.bag(); s.phrase("設備乖乖")
    x = s.line("剩", TX, 9, 0xB8FFB0, None, 9, 16)
    x = TX + 10 + s.small(TX + 10, 15, "45", 0xB8FFB0)
    s.line("天", x + 1, 9, 0xB8FFB0, None, 9, 16)
    out.append(("有效期限倒數", s))

    s = Screen(); s.bag(old=True); s.phrase("設備乖乖", 0x9A9A9A, GRAY); s.ecg(20, old=True)
    s.line("過期", 52 - 17, 9, RED, None, 9, 16); s.bug(3, 11)
    out.append(("過期：變灰、心跳停、Bug 直接爬過去", s))

    s = Screen(); s.bag(); s.phrase("資料庫乖乖")
    out.append(("超過 4 字會捲動（開頭）", s))
    return out


def write_png(path, rows):
    raw = b"".join(b"\x00" + bytes(v for c in r for v in ((c >> 16) & 255, (c >> 8) & 255, c & 255)) for r in rows)
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", len(rows[0]), len(rows), 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    open(path, "wb").write(png)


def sheet(scs, scale=10, cols=2, gap=12):
    cw, ch = W * scale, H * scale
    tw = cols * cw + (cols + 1) * gap
    nrow = (len(scs) + cols - 1) // cols
    th = nrow * ch + (nrow + 1) * gap
    img = [[0x1A1A1A] * tw for _ in range(th)]
    for i, (_, sc) in enumerate(scs):
        ox = gap + (i % cols) * (cw + gap)
        oy = gap + (i // cols) * (ch + gap)
        for y in range(H):
            for x in range(W):
                c = sc.px[y][x] or 0x0A0A0A
                for yy in range(1, scale - 1):     # LED look: 1 px dark border per dot
                    for xx in range(1, scale - 1):
                        img[oy + y * scale + yy][ox + x * scale + xx] = c
    return img


def main():
    scs = scenes()
    if len(sys.argv) == 2 and sys.argv[1] == "--check":
        for i, (name, _) in enumerate(scs, 1):
            print(f"{i}. {name}")
        print("只檢查，沒有寫檔。")
        return
    if len(sys.argv) != 3 or sys.argv[1] != "--out":
        sys.exit(__doc__)
    path = sys.argv[2]
    if os.path.exists(path):
        sys.exit(f"{path} 已存在，不覆寫；請換新檔名")
    write_png(path, sheet(scs))
    for i, (name, _) in enumerate(scs, 1):
        print(f"{i}. {name}")
    print(f"已寫入 {path}")


if __name__ == "__main__":
    main()
