"""Lua 5.1 gate for BullyTGD.

1. Syntax: every .lua file under the addon (tests and tools included) parses with real Lua 5.1.
2. Load: the TOC's files run in order against the mock WoW API in wowmock.lua, with no saved
   variables and the TOC's ## fields behind C_AddOns.GetAddOnMetadata. Reports load-time errors
   and global writes outside the allow-list.
3. Tests: every tests/test_*.lua runs. A test file registers cases with Test(name, fn). Each case
   gets a fresh Lua runtime, runs tests/support.lua, then the file, then only its own function, so
   nothing leaks from one case to the next. A case fails by raising an error.

Usage: python -P luacheck51.py <addon dir> [toc name] [--test file.lua ...]
"""
import re
import sys
from pathlib import Path
from typing import NamedTuple

from lupa import lua51

ADDON = "BullyTGD"
ALLOWED_GLOBALS = {"BullyTGDDB", "BullyTGDCharDB", "BullyTGD_OnAddonCompartmentClick", "BullySettingsCategory", "SLASH_BULLYTGD1", "SLASH_BULLYTGD2", "SLASH_BULLYTGD3"}
MOCK = Path(__file__).resolve().parent / "wowmock.lua"

COMPILE = "function(src, name) local f, e = loadstring(src, name) if f then return f, false end return false, e end"
RUN = (
    "function(f, env, ...) setfenv(f, env) local a, n = {...}, select('#', ...)"
    " local ok, e = xpcall(function() return f(unpack(a, 1, n)) end,"
    " function(m) return debug.traceback(tostring(m), 2) end) return ok, tostring(e) end"
)


def read(path):
    return path.read_text(encoding="utf-8-sig")


class Toc(NamedTuple):
    files: list
    metadata: dict


def read_toc(addon, toc_name):
    path = addon / toc_name
    if not path.exists():
        return None
    files, metadata = [], {}
    for line in (line.strip() for line in read(path).splitlines()):
        if line.startswith("##"):
            key, _, value = line[2:].partition(":")
            metadata[key.strip()] = value.strip()
        elif line and not line.startswith("#"):
            files.append(line.replace("\\", "/"))
    return Toc(files, metadata)


class World:
    """One Lua runtime with the mock WoW API, the TOC's sources and the tests' support file."""

    def __init__(self, addon, toc):
        self.lua = lua51.LuaRuntime(unpack_returned_tuples=True)
        self.compile = self.lua.eval(COMPILE)
        self.run = self.lua.eval(RUN)
        self.writes = self.lua.table()
        self.ns = self.lua.table()
        allowed = self.lua.table_from({k: True for k in ALLOWED_GLOBALS})
        mock, err = self.compile(read(MOCK), "@wowmock.lua")
        self.G = mock(allowed, self.writes, self.lua.table())
        metadata = self.lua.table_from(toc.metadata)
        self.lua.eval("function(G, name, fields) G.__world.metadata[name] = fields end")(self.G, ADDON, metadata)
        self.sources = []
        for rel in toc.files:
            path = addon / rel
            if path.suffix.lower() == ".lua" and path.exists():
                self.sources.append((rel, read(path)))
        toc = self.lua.table()
        for i, (rel, src) in enumerate(self.sources, 1):
            toc[i] = self.lua.table(name=rel, source=src)
        self.lua.eval("function(G, k, v) rawset(G, k, v) end")(self.G, "__toc", toc)

    def load_file(self, path, name):
        fn, err = self.compile(read(path), "@" + name)
        if not fn:
            return False, "SYNTAX " + str(err)
        return self.run(fn, self.G, ADDON, self.ns)


def failure_text(res):
    head, _, trace = res.partition("\nstack traceback:")
    lines = head.split("\n")
    where = re.search(r"\b(test_\w+\.lua:\d+)", trace)
    if where and where.group(1) not in lines[0]:
        lines[0] += " (" + where.group(1) + ")"
    return " ".join(line.strip() for line in lines)


def check_syntax(addon):
    problems = 0
    lua = lua51.LuaRuntime(unpack_returned_tuples=True)
    compile = lua.eval(COMPILE)
    files = sorted(p for p in addon.rglob("*.lua") if ".git" not in p.parts)
    for p in files:
        fn, err = compile(read(p), "@" + str(p.relative_to(addon)))
        if not fn:
            problems += 1
            print("SYNTAX", err)
    print(f"syntax: {len(files)} files checked")
    return problems


def check_load(addon, toc):
    problems = 0
    world = World(addon, toc)
    for rel, src in world.sources:
        ok, res = world.load_file(addon / rel, rel)
        if not ok:
            problems += 1
            print("LOAD ERROR", rel, failure_text(res))
    for i in range(1, len(world.writes) + 1):
        problems += 1
        print("GLOBAL WRITE", world.writes[i])
    print(f"load: {len(toc.files)} TOC entries run")
    return problems


def case_names(addon, toc, support, test):
    world = World(addon, toc)
    for path, name in ((support, "support.lua"), (test, test.name)):
        ok, res = world.load_file(path, name)
        if not ok:
            return None, failure_text(res)
    names = world.G["CaseNames"]()
    return [names[i] for i in range(1, len(names) + 1)], None


def run_case(addon, toc, support, test, case):
    world = World(addon, toc)
    for path, name in ((support, "support.lua"), (test, test.name)):
        ok, res = world.load_file(path, name)
        if not ok:
            return False, failure_text(res)
    ok, res = world.run(world.G["RunCase"], world.G, case)
    return ok, "" if ok else failure_text(res)


def run_tests(addon, toc, tests):
    support = addon / "tests" / "support.lua"
    problems = ran = 0
    for test in tests:
        names, err = case_names(addon, toc, support, test)
        if names is None or not names:
            problems += 1
            print("FAIL", test.name, err or "registered no tests")
            continue
        for case in names:
            ran += 1
            ok, res = run_case(addon, toc, support, test, case)
            if ok:
                print("PASS", test.name + ":", case)
            else:
                problems += 1
                print("FAIL", test.name + ":", case, "->", res)
    print(f"tests: {ran} run")
    return problems


def find_tests(addon, wanted):
    if not wanted:
        return sorted((addon / "tests").glob("test_*.lua")), 0
    found, missing = [], 0
    for name in wanted:
        for candidate in (Path(name), addon / "tests" / name):
            if candidate.is_file():
                found.append(candidate)
                break
        else:
            missing += 1
            print("TEST MISSING", name)
    return found, missing


def main():
    args = sys.argv[1:]
    wanted = []
    while "--test" in args:
        i = args.index("--test")
        wanted.append(args[i + 1])
        del args[i:i + 2]
    addon = Path(args[0]).resolve()
    toc_name = args[1] if len(args) > 1 else addon.name + ".toc"

    problems = check_syntax(addon)
    toc = read_toc(addon, toc_name)
    if toc is None:
        print("no TOC", addon / toc_name)
        return 1
    for rel in toc.files:
        if not (addon / rel).exists():
            problems += 1
            print("TOC MISSING FILE", rel)
    problems += check_load(addon, toc)
    tests, missing = find_tests(addon, wanted)
    problems += missing
    problems += run_tests(addon, toc, tests)
    print("OK" if problems == 0 else f"{problems} problem(s)")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
