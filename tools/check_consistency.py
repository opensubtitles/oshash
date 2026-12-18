#!/usr/bin/env python3
"""Check that the version, the language lists and the site agree. Needs no toolchains."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
errors = []


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


def check(ok, message):
    if not ok:
        errors.append(message)


# One version everywhere (test_all.sh checks the headers of the implementations).
version = read("VERSION").strip()
lock = json.loads(read("package-lock.json"))
versions = {
    "package.json": json.loads(read("package.json"))["version"],
    "package-lock.json": lock["version"],
    "package-lock.json (root package)": lock["packages"][""]["version"],
}
for name in ("Cargo.toml", "Cargo.lock"):
    path = f"implementations/rust/{name}"
    versions[path] = re.search(r'name = "oshash"\nversion = "(.+?)"', read(path)).group(1)
for path, found in versions.items():
    check(found == version, f"{path} says {found}, VERSION says {version}")
check(f"(OSHash) v{version} " in read("public/oshash.js").splitlines()[0],
      f"public/oshash.js does not say v{version} in its first line")
check(f"## {version} " in read("CHANGELOG.md"), f"CHANGELOG.md has no entry for {version}")

# The site, the dev server, the test suite and the directories list the same languages.
app, server, suite = read("public/app.js"), read("server.js"), read("test_all.sh")
entry = r"'(\w+)': '(\w+/[\w./]+)'"
names = dict(re.findall(r"\{ id: '(\w+)', name: '([^']+)'", app))
site_files = dict(re.findall(entry, app))
server_files = dict(re.findall(entry, server))
suite_names = {name for _, name in re.findall(r'^run_test "(\w+)" "([^"]+)"', suite, re.M)}
directories = {p.name for p in (ROOT / "implementations").iterdir() if p.is_dir()}

check(set(names) == directories, f"app.js and implementations/ differ: {set(names) ^ directories}")
check(set(names.values()) == suite_names,
      f"app.js and test_all.sh differ: {set(names.values()) ^ suite_names}")
check(site_files == server_files, "source paths in app.js and server.js differ")
check(set(site_files) == set(names), f"languages without a source path: {set(site_files) ^ set(names)}")
for path in site_files.values():
    check((ROOT / "implementations" / path).is_file(), f"missing source: implementations/{path}")

# The published results cover every language, and all of them pass.
results = {r["language"]: r["status"] for r in json.loads(read("public/test-results.json"))}
check(set(results) == set(names.values()), "test-results.json does not list the same languages")
bad = [name for name, status in results.items() if status != "PASS"]
check(not bad, f"test-results.json: not passing: {bad}")

# Local links on the page lead somewhere.
html = read("public/index.html")
ids = set(re.findall(r'\bid="([^"]+)"', html))
for link in re.findall(r'(?:href|src)="([^"]+)"', html):
    if re.match(r"[a-z]+:|//", link):
        continue
    path, _, anchor = link.partition("#")
    path = path.split("?")[0]
    check(not path or (ROOT / "public" / path).exists(), f"index.html: broken link {link}")
    check(path or not anchor or anchor in ids, f"index.html: broken anchor {link}")

for error in errors:
    print(f"ERROR: {error}", file=sys.stderr)
if errors:
    sys.exit(1)
print(f"OK: v{version}, {len(names)} languages")
