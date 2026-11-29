"""구역별 분당 골드 · XP 표 (wall_sim 의 몬스터 / 처치 속도 식 그대로, Config 에서 읽은 값). 11-29 도꾸 님
  A) 같은 사람(같은 DPS)이 2~8구역 어디서 사냥하느냐에 따라: 기준 = 각 구역 관문에 처음 도달한 순간의 DPS
  B) 각 구역에 처음 도달한 순간의 DPS 로 그 구역에서 (= 구역을 올라갈수록 늘어야 한다)
"""
import importlib.util, os
HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("wall_sim", os.path.join(HERE, "wall_sim.py"))
W = importlib.util.module_from_spec(spec)
spec.loader.exec_module(W)


def per_min(zone, dps):
    m = W.mob_stats(zone)
    kills = min(float(W.KILLS_PER_MIN_REF), 60.0 * dps / m["hp"])
    return kills * m["gold"], kills * m["xp"], kills


def fmt(n):
    return "{:,.0f}".format(n)


marks = W.simulate()
zones = range(2, 9)
print("== B) 각 구역에 처음 도달한 순간의 DPS 로 그 구역에서 (분당) ==")
print("구역 | 도달 DPS | 처치/분 | 골드/분 | XP/분 | 같은 DPS로 앞 구역 대비 골드 | XP")
prev = None
for z in zones:
    if z not in marks: continue
    d = marks[z]["dps"]
    g, x, k = per_min(z, d)
    gp, xp_ = per_min(z - 1, d)[:2]
    print("%d | %s | %.0f | %s | %s | %+.0f%% | %+.0f%%" % (z, fmt(d), k, fmt(g), fmt(x), (g / gp - 1) * 100, (x / xp_ - 1) * 100))
print()
print("== A) 같은 DPS 로 어느 구역에서 사냥하느냐 (기준 DPS = 표 왼쪽 구역 도달 순간) · 골드/분 (XP/분) ==")
print("기준 \\ 사냥 구역 | " + " | ".join(str(z) for z in zones))
for ref in zones:
    if ref not in marks: continue
    d = marks[ref]["dps"]
    cells = []
    for z in zones:
        g, x, _ = per_min(z, d)
        cells.append("%s (%s)" % (fmt(g), fmt(x)))
    print("%d구역 도달 DPS %s | %s" % (ref, fmt(d), " | ".join(cells)))
