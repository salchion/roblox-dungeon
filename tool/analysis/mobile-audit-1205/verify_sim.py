# 창 자동 맞춤 계산 (12-05): 각 창의 화면 배율 · 위/아래/좌우 여백(px)을 15개 해상도에서 계산한다.
#   코드 식을 그대로 옮긴 것: PlayerClient fitEnhance, Shared/GachaPanel, AugClient.fitPanel, ChestOpenClient.fit,
#   CodexClient.fitPanel, DungeonDepthClient.refit, TowerClient.refit, OddsClient.fit/place.
#   가정: 상단바 36 · 아래 인셋 0, UiMul 1. HUD · MobileScale 배율 = clamp(min(w/1100, h/720), 0.55, 1).
#   판정: 위 여백 >= 상단바+8(44), 아래 >= 8, 좌우 >= 0. "상단바 겹침" = 위 여백 < 36.
import sys
TOP, BOT = 36, 0
RES = [(568,320),(640,360),(667,375),(740,360),(844,390),(896,414),(932,430),(1024,500),(1024,768),(1180,820),(1280,720),(1920,1080),(414,896),(375,667),(820,1180)]
cl = lambda x, a, b: max(a, min(b, x))
def hud(w, h): return cl(min(w / 1100, h / 720), 0.55, 1)
def avail(h): return h - TOP - BOT - 16

def enhance(w, h):
    s = hud(w, h) * cl(avail(h) / 680, .45, 1); return s, 440, 680, 340, 340
def gacha(w, h):
    s = hud(w, h) * cl(min((w - 20) / 720, avail(h) / 610), .45, 1); return s, 720, 610, 305, 305
def aug(w, h):
    f = cl(min((w - 20) / 1000, avail(h) / 600), .45, 1); H = cl(avail(h) / f, 592, 600); return f, 1000, H, H / 2, H / 2
def chest(w, h):
    s = cl(min(w / 640, avail(h) / 440), .5, 1.2); return s, 640, None, 160, 209
def codex(w, h):
    s = cl(min(w / 540, h / 560, avail(h) / 520), .55, 1); H = min(520, avail(h) / s); return s, 500, H, H / 2, H / 2
def depth(w, h):
    s = hud(w, h) * min(1, (w - 24) / 780, avail(h) / 520); return s, 780, 520, 260, 260
def tower(w, h):
    s = min(1, (w - 24) / 440, avail(h) / 360); return s, 440, 360, 180, 180
def odds(w, h):
    s = cl(min(w / 900, h / 640, avail(h) / 520), .6, 1); W = min(640, (w - 16) / s); H = min(520, avail(h) / s); return s, W, H, H / 2, H / 2

WIN = {"강화": enhance, "뽑기": gacha, "증강": aug, "상자": chest, "도감": codex, "던전깊이": depth, "탑": tower, "확률표": odds}
bad = 0
for name, f in WIN.items():
    print(f"\n## {name}\n해상도 | 배율 | 위 | 아래 | 좌우 | 판정")
    for w, h in RES:
        s, W, H, up, dn = f(w, h)
        cy = h / 2 + (TOP - BOT) / 2
        top, bot, side = cy - up * s, h - (cy + dn * s), (w - W * s) / 2
        ok = top >= TOP + 8 - 0.01 and bot >= 8 - 0.01 and side >= -0.01
        tag = "OK" if ok else ("상단바 겹침" if top < TOP else "화면 밖" if bot < 0 or side < 0 else "여백 부족")
        bad += not ok
        print(f"{w}x{h} | {s:.3f} | {top:.0f} | {bot:.0f} | {side:.0f} | {tag}")
print(f"\n기준 미달 칸: {bad}")
