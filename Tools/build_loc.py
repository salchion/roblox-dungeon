# Tools/build_loc.py: 크리에이터 허브에서 내려받은 번역표(Tools/loc_table.csv)로 언어별 모듈(Shared/Loc_<언어>.lua)을 만든다.
# 번역표를 새로 내려받으면 loc_table.csv 를 덮어쓰고 `python3 Tools/build_loc.py` 를 다시 돌린다.
import csv, json, os, re
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
LANGS = ["ko", "ja", "de", "fr", "es", "pt", "zh-hans"]

def lua(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\r", "") + '"'

SPEC = re.compile(r'%(?:%|[0-9]*\.?[0-9]*[dsf])')
DELIM = re.compile(r'(<[^>]*>|\n)')

def specs(x):
    return [m for m in SPEC.findall(x) if m != '%%']

def convert(x):
    """%d / %f -> {numberN}, %s -> {textN} (번호는 나온 순서), %% -> %"""
    counter = [0]
    def sub(m):
        t = m.group(0)
        if t == '%%': return '%'
        counter[0] += 1
        return "{%s%d}" % ("text" if t.endswith("s") else "number", counter[0])
    return SPEC.sub(sub, x)

# (12-01 도꾸 님 · 클로드) 기계 번역 문맥 오류 바로잡기: 표(loc_table.csv)가 먼저 정한 번역은 사전으로 덮어쓸 수 없어서, 마지막에 한 번 더 고친다.
#   뜻이 바뀌는 오역(field=밭, Execute=실행, Auto-Loot=약탈, Idle=유휴/アイドル, Deadeye 깨짐)과 갈린 표기(Rec.)만 넣는다. 언어별 (정규식, 바꿀 말).
FIX = {
    "ko": [
        (r"밭을 준비", "필드를 준비"), (r"밭 준비", "필드 준비"),
        (r"유휴 상태", "방치"), (r"유휴", "방치"),
        (r"자동 약탈", "자동 줍기"),  # (게임 안 표기 "Auto-Loot" = 자동 줍기에 맞춘다)
        (r"· (?:레코드?|Rec\.) ⚡", "· 권장 ⚡"),
        # (12-04 코드 전수점검) 용어 / 표기 통일: 같은 대상을 두 이름으로 부르던 줄
        (r"최종 군주", "최후의 군주"),          # 배너 · 포탈 2줄만 남아 있던 표기
        (r"레벨\.(?=\{number\d+\})", "Lv."),   # "레벨.{n}" (Lv. 를 바꾸면서 마침표가 남은 5줄)
        (r"최적: 구역", "가장 먼 구역"),        # "Field (best: Zone 11)" = 가장 먼 구역이 자연스럽다 (4줄)
        # (12-05) 용어 통일 규칙: 표를 다시 받아도 유지된다 (전투력 / 구역 / 보스 러시 / 데드아이)
        (r"⚡ 파워 ", "⚡ 전투력 "), (r"파워를 높", "전투력을 높"), (r"(\d|\}) 파워 달성", r"\1 전투력 달성"), (r"추천 파워", "추천 전투력"),
        (r"베스트 존 ", "가장 먼 구역 "), (r"(^|[^가-힣])존 (?=\{number)", r"\1구역 "),
        (r"보스 ?러쉬", "보스 러시"),
        (r"데드 아이", "데드아이"),
    ],
    "de": [
        (r"Boss-Angriffs?-", "Boss-Rush-"), (r"Boss-Angriffs?", "Boss Rush"),  # Boss Rush 는 고유 이름 (기계 번역 "Boss-Angriff" = 보스 공격)
    ],
    "zh-hans": [
        (r"八月", "Aug_"),  # "Aug_" (효과음 이름 접두사) 를 8월로 번역한 것
    ],
    "ja": [
        (r"畑の入り口", "フィールドの入り口"), (r"畑を準備中", "フィールドを準備中"), (r"畑の準備中", "フィールドの準備中"),
        (r"東の畑", "東のフィールド"), (r"畑に入る", "フィールドに入る"), (r"畑の端", "フィールドの端"),
        (r"アイドル状態", "放置"), (r"アイドル", "放置"),
        (r"自動略奪", "自動回収"),
        (r"デイアアイ", "デッドアイ"), (r"デイアイト", "デッドアイ"),
        (r"· (?:レコメンド|レコード|Rec\.) ⚡", "· 推奨 ⚡"),
    ],
}
# 원문 하나만 콕 집어 고치는 것 (언어별 전체 번역문)
OVERRIDE = {
    "Zone {number1} · Execute  ": {"ko": "구역 {number1} · 처형", "ja": "ゾーン {number1} · 処刑"},
    # (12-04 코드 전수점검) 한국어 톤 통일: 높임말(~습니다)이 섞여 있던 자주 뜨는 알림을 나머지 문장과 같은 해요체로
    "💰 A Golden Goblin appeared in Zone {number1} · Meadow! Catch it for a jackpot! ({number2}s)": {
        "ko": "💰 골든 고블린이 구역 {number1} · 초원에 나타났어요! 잡으면 대박을 얻을 수 있어요! ({number2}초)"},
    "A new dungeon theme can now appear (Ice Fortress, Level {number1}+). Pick a depth: deeper means better drop odds and tougher bosses. A marker now points to the gate.": {
        "ko": "새로운 던전 테마가 나타날 수 있어요 (얼음 요새, 레벨 {number1}+). 깊이를 골라요: 더 깊을수록 더 좋은 드롭 확률과 더 강한 보스를 만날 수 있어요. 이제 마커가 게이트를 가리켜요."},
    "Loading the world...  ·  Press Q to dash. Narrowly dodging enemy shots gives a bonus.": {
        "ko": "세계 로딩 중... · Q를 눌러 대시해요. 적의 공격을 간발의 차로 피하면 보너스를 받아요."},
    "Good to know for the field: press Q to burst forward in your moving direction ({number1} in a row, recharges every {number2}s). Narrowly dodge enemy shots for a bonus!": {
        "ko": "필드에서 유용해요: Q를 누르면 이동 방향으로 돌진해요 ({number1}회 연속 사용 가능, {number2}초마다 재충전). 적의 공격을 간발의 차로 피하면 보너스를 받아요!"},
}

def fix(lang, src, tr):
    if src in OVERRIDE and lang in OVERRIDE[src]:
        return OVERRIDE[src][lang]
    for pattern, repl in FIX.get(lang, []):
        tr = re.sub(pattern, repl, tr)
    return tr

LANG_COL = {"ja": 1, "de": 2, "fr": 3, "es": 4, "pt": 5, "zh-hans": 6, "ko": 7}

def tr_pairs(lang):
    """Tools/missing_en.json 의 영어 목록(번호)과 Tools/tr/*.txt (번호¦ja¦de¦fr¦es¦pt¦zh, 빈 칸은 영어 그대로 둠)에서 [영어, 번역] 쌍을 만든다."""
    col = LANG_COL.get(lang)
    path = os.path.join(HERE, "missing_en.json")
    folder = os.path.join(HERE, "tr")
    if not col or not os.path.exists(path) or not os.path.isdir(folder): return []
    english = json.load(open(path, encoding="utf-8"))
    out = []
    for name in sorted(os.listdir(folder)):
        if not name.endswith(".txt"): continue
        for line in open(os.path.join(folder, name), encoding="utf-8").read().split("\n"):
            parts = line.split("¦")
            if len(parts) <= col or not parts[0].strip().isdigit(): continue
            en, tr = english[int(parts[0])], parts[col].strip()
            if not tr: continue
            holes = lambda x: sorted(re.findall(r"\{(?:number|text)\d+\}", x))
            if holes(en) != holes(tr):
                print("건너뜀 (자리표시자 다름):", lang, parts[0], en[:50].replace("\n", "⏎"))
                continue
            out.append((en, tr))
    return out

def own_pairs(lang):
    """우리가 손으로 만든 사전(Tools/ko_pairs.json 등)에서 [영어, 번역] 쌍을 읽는다. 지금은 한국어만 있다."""
    path = os.path.join(HERE, {"ko": "ko_pairs.json"}.get(lang, "none"))
    if not os.path.exists(path): return []
    out = []
    for en, tr in json.load(open(path, encoding="utf-8")):
        if specs(en) != specs(tr): continue  # 자리표시자 순서 / 개수가 다르면 건너뛴다
        out.append((en, tr))
        ep, tp = DELIM.split(en), DELIM.split(tr)
        if len(ep) > 1 and len(ep) == len(tp) and all(a == b for a, b in zip(ep[1::2], tp[1::2])): # 태그 / 줄바꿈 순서가 같으면 조각 단위로도
            for a, b in zip(ep[0::2], tp[0::2]):
                a, b = a.strip(), b.strip()
                if a and b and specs(a) == specs(b): out.append((a, b))
    return [(convert(a), convert(b)) for a, b in out]

rows = list(csv.reader(open(os.path.join(HERE, "loc_table.csv"), encoding="utf-8-sig")))
head = rows[0]
src_i = head.index("Source")
for lang in LANGS:
    col = head.index(lang)
    exact, tmpl, seen = [], [], set()
    for r in rows[1:]:
        if len(r) <= col: continue
        src, tr = r[src_i], r[col]
        if not src or not tr or tr == src or src in seen: continue
        seen.add(src)
        (tmpl if re.search(r"\{(?:number|text)\d+\}", src) else exact).append((src, tr))
        # 여러 줄 묶음은 줄 단위로도 넣는다 (게임 글자는 줄 / 색 태그 조각으로 따로 찾는다). 줄 수가 같을 때만.
        sl, tl = src.split("\n"), tr.split("\n")
        if len(sl) > 1 and len(sl) == len(tl):
            for a, b in zip(sl, tl):
                a, b = a.strip(), b.strip()
                if a and b and a != b and a not in seen:
                    seen.add(a)
                    (tmpl if re.search(r"\{(?:number|text)\d+\}", a) else exact).append((a, b))
    for src, tr in own_pairs(lang) + tr_pairs(lang): # 번역표(CSV)에 없는 글자만 우리 사전으로 채운다
        is_tmpl = re.search(r"\{(?:number|text)\d+\}", src) is not None
        # (틀은 영어와 번역이 같아도 넣는다: "[{text1}] {text2}" 처럼 구조만 맞추고 안쪽 이름을 번역하는 틀)
        if src in seen or (not is_tmpl and (not re.search(r"[A-Za-z]{3,}", src) or src == tr)): continue
        if is_tmpl and src == tr and "{number" not in src and not re.sub(r"\{(?:number|text)\d+\}|\s", "", src):
            continue # ("{text1} {text2}" 처럼 고정 글자가 없는 구조 틀은 아무 문장에나 걸려서 뺀다)
        seen.add(src)
        (tmpl if re.search(r"\{(?:number|text)\d+\}", src) else exact).append((src, tr))
    # 덜 막연한 패턴이 먼저: {text} 자리가 적고 고정 글자가 긴 것부터 (아무 글자나 받는 패턴이 먼저 잡아채지 않게)
    exact = [(a, fix(lang, a, b)) for a, b in exact]
    tmpl = [(a, fix(lang, a, b)) for a, b in tmpl]
    tmpl.sort(key=lambda pair: (len(re.findall(r"\{text\d+\}", pair[0])), -len(re.sub(r"\{(?:number|text)\d+\}", "", pair[0]))))
    base = "Loc_" + lang.replace("-", "_")
    # Studio 스크립트 한도(약 200KB) 때문에 한 파일이 ~110KB 를 넘지 않게 나눈다: Loc_xx, Loc_xx_2, Loc_xx_3 ... (게임이 차례로 찾아 합친다)
    LIMIT = 110000
    lines_exact = ["\t\t[%s] = %s," % (lua(a), lua(b)) for a, b in exact]
    lines_tmpl = ["\t\t{ %s, %s }," % (lua(a), lua(b)) for a, b in tmpl]
    chunks, cur, size = [], ([], []), 0
    for kind, lines in (("e", lines_exact), ("t", lines_tmpl)):
        for line in lines:
            if size + len(line.encode("utf-8")) > LIMIT:
                chunks.append(cur)
                cur, size = ([], []), 0
            cur[0 if kind == "e" else 1].append(line)
            size += len(line.encode("utf-8"))
    chunks.append(cur)
    for old in os.listdir(os.path.join(ROOT, "Shared")):
        if old == base + ".lua" or re.fullmatch(re.escape(base) + r"_\d+\.lua", old): os.remove(os.path.join(ROOT, "Shared", old))
    for index, (ex, tp) in enumerate(chunks, 1):
        name = base if index == 1 else "%s_%d" % (base, index)
        out = ["-- %s (ReplicatedStorage 안의 ModuleScript, 이름: %s)" % (name, name),
               "-- 자동 생성 파일: Tools/build_loc.py 가 Tools/loc_table.csv (+ 우리 사전) 에서 만든다. 직접 고치지 않는다.",
               "return {", "\texact = {"] + ex + ["\t},", "\ttemplates = {"] + tp + ["\t},", "}", ""]
        path = os.path.join(ROOT, "Shared", name + ".lua")
        open(path, "w", encoding="utf-8").write("\n".join(out))
        print(name, len(ex), len(tp), os.path.getsize(path))

# manifest.json 에 Shared/Loc_*.lua 모듈이 모두 들어 있게 맞춘다 (나뉜 파일이 늘거나 줄어도 자동으로)
manifest_path = os.path.join(ROOT, "manifest.json")
manifest = json.load(open(manifest_path, encoding="utf-8"))
files = [f for f in manifest["files"] if not re.fullmatch(r"Shared/Loc_[A-Za-z_0-9]+\.lua", f["path"])]
for name in sorted(os.listdir(os.path.join(ROOT, "Shared"))):
    if re.fullmatch(r"Loc_[A-Za-z_0-9]+\.lua", name):
        files.append({"path": "Shared/" + name, "parent": "ReplicatedStorage", "name": name[:-4], "class": "ModuleScript", "overwrite": True})
manifest["files"] = files
json.dump(manifest, open(manifest_path, "w", encoding="utf-8"), ensure_ascii=False, indent=2)
open(manifest_path, "a").write("\n")
