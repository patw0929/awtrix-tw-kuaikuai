#!/usr/bin/env python3
"""把常用中文字做成字型子集，嵌進 app。

python3 scripts/build.py --check   只統計，不寫檔
python3 scripts/build.py --write   寫出 app/kuaikuai.be（不留備份）

來源：
- app/kuaikuai.src.be（app 原始碼，FONT_HEX 標記處放字型）
- assets/cjk_font.bin（Fusion Pixel 8px，每字 9 bytes：2 bytes 碼位＋7 列點陣；OFL 1.1）
字集：Big5 常用字（A440–C67E，5401 字）＋全形標點＋下面 EXTRA 的字
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "app", "kuaikuai.src.be")
OUT = os.path.join(ROOT, "app", "kuaikuai.be")
FONT = os.path.join(ROOT, "assets", "cjk_font.bin")

# 介面用字、全形標點、常見但不在 Big5 常用字裡的字
EXTRA = ("過期請換新拜拜剩天隻乖"
         "，。、！？：；「」『』（）《》〈〉…—～・♥★☆○●◎□■△▲▽▼◇◆←→↑↓✓✔"
         "０１２３４５６７８９ＡＢＣＤＥＦＧＨＩＪＫＬＭＮＯＰＱＲＳＴＵＶＷＸＹＺ"
         "伺镜啰喔")


def big5_common():
    out = []
    for hi in range(0xA4, 0xC7):
        for lo in list(range(0x40, 0x7F)) + list(range(0xA1, 0xFF)):
            if (hi << 8 | lo) > 0xC67E:
                break
            try:
                out.append(bytes([hi, lo]).decode("big5"))
            except UnicodeDecodeError:
                pass
    return "".join(out)


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("--check", "--write"):
        sys.exit(__doc__)
    font = open(FONT, "rb").read()
    glyphs = {int.from_bytes(font[i:i + 2], "big"): font[i:i + 9] for i in range(0, len(font), 9)}
    common = big5_common()
    want = sorted({ord(c) for c in common + EXTRA if ord(c) > 0x7F})
    have = [c for c in want if c in glyphs]
    miss = [chr(c) for c in want if c not in glyphs]
    blob = b"".join(glyphs[c] for c in have)
    print(f"Big5 常用字 {len(common)}，想要 {len(want)} 字，字型有 {len(have)}，缺 {len(miss)}：{''.join(miss)}")
    print(f"字型子集 {len(blob)} bytes，嵌入 app 後約 {len(blob) * 2 // 1024} KB（十六進位）")
    src = open(SRC, encoding="utf-8").read()
    if '[bytes("FONT_HEX")]' not in src:
        sys.exit("app/kuaikuai.src.be 裡找不到 [bytes(\"FONT_HEX\")] 標記")
    # 時鐘上一個 bytes 物件最多 32 KB（實測超過的部分會被截掉），所以分塊
    gpc = int(re.search(r"^var GPC = (\d+)", src, re.M).group(1))
    chunks = []
    for c0 in range(0, len(blob), gpc * 9):
        part = blob[c0:c0 + gpc * 9]
        lines = [part[i:i + 900].hex() for i in range(0, len(part), 900)]
        chunks.append('bytes(\n  "' + '" +\n  "'.join(lines) + '")')
    print(f"分 {len(chunks)} 塊，每塊最多 {gpc} 字（{gpc * 9} bytes）")
    app = src.replace('[bytes("FONT_HEX")]', "[\n" + ",\n".join(chunks) + "]")
    print(f"app 產物 {len(app.encode())} bytes → {os.path.relpath(OUT, ROOT)}")
    if sys.argv[1] == "--check":
        print("只檢查，沒有寫檔。")
        return
    open(OUT, "w", encoding="utf-8").write(app)
    print("已寫入。")


if __name__ == "__main__":
    main()
