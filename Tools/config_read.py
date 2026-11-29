"""Shared/Config.lua · Shared/ConfigField.lua 에서 숫자 표를 그대로 읽는다 (시뮬 도구가 옛 값을 들고 있지 않게, 11-29 도꾸 님).
read_list("Health", block="ZoneDanger") -> [1, 1.5, 9, ...]   /   read_map("LordHealth") -> {3: 6, 4: 10}
"""
import os, re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FILES = [os.path.join(ROOT, "Shared", "ConfigField.lua"), os.path.join(ROOT, "Shared", "Config.lua")]


def _source(block):
    for path in FILES:
        text = open(path, encoding="utf-8").read()
        if block is None:
            yield text
            continue
        m = re.search(r"\b%s\s*=\s*\{" % re.escape(block), text)
        if m:
            yield text[m.end():]


def _table(key, block):
    for text in _source(block):
        m = re.search(r"(?m)^\s*%s\s*=\s*\{([^{}]*)\}" % re.escape(key), text)
        if m:
            return m.group(1)
    raise KeyError("Config 에서 못 찾음: %s.%s" % (block, key))


def _num(x):
    x = x.strip()
    return int(x) if re.fullmatch(r"-?\d+", x) else float(x)


def read_list(key, block=None):
    return [_num(x) for x in _table(key, block).split(",") if x.strip()]


def read_map(key, block=None):
    return {int(k): _num(v) for k, v in re.findall(r"\[(\d+)\]\s*=\s*([-\d.]+)", _table(key, block))}
