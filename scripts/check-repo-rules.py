#!/usr/bin/env python3
"""Mechanical checks for rules that used to live only in agent-facing prose.

Run from anywhere: `python3 scripts/check-repo-rules.py`. Exit 1 on any violation.
CI runs it before the build. Each check names the rule it replaces.
"""
from __future__ import annotations

import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SKILL = ROOT / ".agents/skills/verify-menupocket"
FEATURES = SKILL / "features"
SCRIPTS = SKILL / "scripts"
APP = ROOT / "MenuPocket"
TESTS = ROOT / "Tests/MenuPocketTests"

errors: list[str] = []


def err(path: pathlib.Path, line: int, msg: str) -> None:
    errors.append(f"{path.relative_to(ROOT)}:{line}: {msg}")


def lines(path: pathlib.Path):
    return enumerate(path.read_text(encoding="utf-8").splitlines(), 1)


def tracked(*patterns: str) -> list[pathlib.Path]:
    out = subprocess.run(["git", "-C", str(ROOT), "ls-files", *patterns],
                         capture_output=True, text=True, check=True).stdout
    return [ROOT / p for p in out.splitlines() if (ROOT / p).is_file()]


def skill_docs() -> list[pathlib.Path]:
    return [p for p in (SKILL / "SKILL.md", *sorted(FEATURES.glob("*.md"))) if p.exists()]


# --- 1. Accessibility handles named in the verification skill exist in the app source.
# Replaces: "keep the verification map's handles current" (drift fixed by hand in #98).
def source_literals() -> set[str]:
    found: set[str] = set()
    for f in APP.rglob("*.swift"):
        text = f.read_text(encoding="utf-8")
        # Every run of identifier characters that directly follows a quote.
        found.update(re.findall(r'"([A-Za-z][A-Za-z0-9_.\-]*)', text))
    return found


DYNAMIC = re.compile(r"(general|\d[\d-]*|[0-9A-Fa-f]{8}(-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12})$")


def resolves(handle: str, literals: set[str]) -> bool:
    """Exact literal, or a literal prefix ("taskGroup", "taskAction-") joined to an
    item literal ("delete", "moveTo-") or a run-time key (general, a date, a UUID)."""
    if handle in literals or DYNAMIC.match(handle):
        return True
    parts = handle.split("-")
    for i in range(1, len(parts)):
        head, tail = "-".join(parts[:i]), "-".join(parts[i:])
        if (head in literals or head + "-" in literals) and (
                resolves(tail, literals) or tail + "-" in literals):
            return True
    return False


def check_handles() -> None:
    literals = source_literals()
    query = re.compile(r"\bid(\^?)=([A-Za-z][A-Za-z0-9_\-]*)(<?)")
    for doc in skill_docs():
        for n, text in lines(doc):
            for prefix, handle, placeholder in query.findall(text):
                if prefix or placeholder:
                    ok = (any(lit.startswith(handle) for lit in literals)
                          or resolves(handle.rstrip("-"), literals))
                else:
                    ok = resolves(handle, literals)
                if not ok:
                    err(doc, n, f"handle `id{prefix}={handle}` is not a string literal in MenuPocket/")
            if text.startswith("Stable handles in the task window:"):
                for handle in re.findall(r"`([A-Za-z][A-Za-z0-9]*)`", text):
                    if handle not in literals:
                        err(doc, n, f"stable handle `{handle}` is not a string literal in MenuPocket/")


# --- 2. Feature recipe files follow the entry contract and are all indexed.
# Replaces the prose "Feature entry contract" in features/README.md.
REQUIRED_H2 = ["Sub-features", "How to get to it (user POV)",
               "Driving it with fixture.sh + mpax", "Gotchas"]


def check_feature_files() -> None:
    if not (FEATURES / "README.md").exists():
        return
    index = (FEATURES / "README.md").read_text(encoding="utf-8")
    indexed = set(re.findall(r"\]\(\./([a-z0-9-]+\.md)\)", index))
    files = {p.name for p in FEATURES.glob("*.md") if p.name != "README.md"}
    for missing in sorted(files - indexed):
        err(FEATURES / "README.md", 1, f"{missing} is not listed under Features")
    for stale in sorted(indexed - files):
        err(FEATURES / "README.md", 1, f"lists {stale}, which does not exist")
    for name in sorted(files):
        path = FEATURES / name
        body = path.read_text(encoding="utf-8").splitlines()
        if not body or not body[0].startswith("# "):
            err(path, 1, "must start with an H1 title")
        h2 = [(i, l[3:].strip()) for i, l in enumerate(body, 1) if l.startswith("## ")]
        if [t for _, t in h2] != REQUIRED_H2:
            err(path, h2[0][0] if h2 else 1, f"H2 sections must be exactly {REQUIRED_H2}, got {[t for _, t in h2]}")
            continue
        drive = h2[2][0]
        first = next((l for l in body[drive:] if l.strip()), "")
        if not first.startswith("Preconditions:"):
            err(path, drive, "the driving section must start with `Preconditions:`")


# --- 3. fixture.sh subcommands and mpax keys the skill documents actually exist.
def check_harness() -> None:
    fixture = (SCRIPTS / "fixture.sh").read_text(encoding="utf-8")
    commands = set(re.findall(r"^\s{4}([a-z-]+)\)", fixture, re.M))
    mpax = (SCRIPTS / "mpax.swift").read_text(encoding="utf-8")
    keymap = re.search(r"let keyCodes[^\[]*\[(.*?)\n\]", mpax, re.S)
    keys = set(re.findall(r'"([a-z0-9]+)":', keymap.group(1))) if keymap else set()
    mods = {"cmd", "shift", "opt", "option", "ctrl", "control"}
    for doc in skill_docs():
        for n, text in lines(doc):
            for cmd in re.findall(r"(?:fixture\.sh|\$F)\s+([a-z][a-z-]+)", text):
                if cmd not in commands:
                    err(doc, n, f"`fixture.sh {cmd}` is not a fixture.sh subcommand")
            for combo in re.findall(r"(?:ax <run> key|`key) ([a-z0-9+]+)\b", text):
                *mod, key = combo.split("+")
                if key not in keys or any(m not in mods for m in mod):
                    err(doc, n, f"`key {combo}` is not supported by mpax.swift keyCodes")


# --- 4. Hosted tests use swept defaults suites and never the real system services.
# Replaces WORKFLOW prose on suite prefixes, login items, and the Carbon hotkey.
def check_tests() -> None:
    sweeper = (TESTS / "TestDefaultsSweeper.swift").read_text(encoding="utf-8")
    block = re.search(r"suitePrefixes = \[(.*?)\]", sweeper, re.S)
    prefixes = re.findall(r'"([^"]+)"', block.group(1)) if block else []
    suite_literal = re.compile(r'(?:suite\w*\s*=\s*|suiteName:\s*)"([^"\\]*)')
    forbidden = {
        r"\bSMAppService\.mainApp\b": "tests must not touch the real login item",
        r"\bSystemLoginItemService\(\)": "inject a fake LoginItemSystemAccess",
        r"\bCarbonHotKeyService\(\)": "inject FakeHotKeyService or a fake HotKeySystemAccess",
    }
    for f in sorted(TESTS.glob("*.swift")):
        for n, text in lines(f):
            for literal in suite_literal.findall(text):
                if not any(literal.startswith(p) for p in prefixes):
                    err(f, n, f'defaults suite "{literal}…" needs a prefix in TestDefaultsSweeper.suitePrefixes')
            for pattern, why in forbidden.items():
                if re.search(pattern, text):
                    err(f, n, why)


# --- 5. Relative links in tracked Markdown resolve (files and in-file anchors).
def slug(heading: str) -> str:
    s = re.sub(r"[`*_]", "", heading.strip().lower())
    s = re.sub(r"[^\w\- ]", "", s)
    return s.replace(" ", "-")


def anchors(path: pathlib.Path) -> set[str]:
    out: set[str] = set()
    in_code = False
    for _, text in lines(path):
        if text.startswith("```"):
            in_code = not in_code
        elif not in_code and text.startswith("#"):
            out.add(slug(text.lstrip("#")))
    return out


def check_links() -> None:
    link = re.compile(r"\]\(([^)\s]+)\)")
    for doc in tracked("*.md"):
        in_code = False
        for n, text in lines(doc):
            if text.startswith("```"):
                in_code = not in_code
            if in_code:
                continue
            for target in link.findall(text):
                if re.match(r"[a-z]+:", target):
                    continue
                path, _, anchor = target.partition("#")
                dest = (doc.parent / path).resolve() if path else doc
                rel = dest.relative_to(ROOT) if dest.is_relative_to(ROOT) else None
                if rel and rel.parts and rel.parts[0] in ("plan", "build"):
                    continue  # ignored by Git; may be absent in a checkout
                if not dest.exists():
                    err(doc, n, f"broken link {target}")
                elif anchor and dest.suffix == ".md" and anchor not in anchors(dest):
                    err(doc, n, f"missing anchor #{anchor} in {target}")


for check in (check_handles, check_feature_files, check_harness, check_tests, check_links):
    check()

if errors:
    print("\n".join(errors))
    print(f"\n{len(errors)} rule violation(s).")
    sys.exit(1)
print("check-repo-rules: OK")
