#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Wuber2.0's version rules: Semantic Versioning 2.0.0 (https://semver.org), from 4.2.1 on.

    python3 tools/semver.py                 check the tree (every push and pull request)
    python3 tools/semver.py --tag v4.2.1    also the tag a release is made from (the release workflow)
    python3 tools/semver.py --next patch    print the next version (patch, minor or major) and change nothing

What is checked:
  1. "## Version" in Wuber2/Wuber2.toc and W.APP_VERSION in Wuber2/Core/Base.lua are the same, and a valid SemVer version
     (MAJOR.MINOR.PATCH, an optional pre-release such as -rc.1; no build metadata, as a tag or a zip name cannot tell two
     builds apart by it).
  2. CHANGELOG.md's first "## " section is that version, and its sections are newest first, each a valid version.
  3. The version is the last released version (the highest tag v<version> at or above FIRST), or one step after it:
     PATCH + 1, MINOR + 1 with PATCH 0, or MAJOR + 1 with MINOR and PATCH 0, optionally as a pre-release; after a
     pre-release also that version itself or a later pre-release of it. No version may be skipped or go back.
  4. With --tag: the tag is v<version> and newer than every other release tag.

Versions before FIRST (0.0.1 to 0.0.5, released before these rules) are left out of rule 3; the first version under the
rules is FIRST itself. The checks need the tags: in GitHub Actions check out with fetch-depth: 0.
"""
import argparse
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FIRST = "4.2.1"
TOC = "Wuber2/Wuber2.toc"
BASE = "Wuber2/Core/Base.lua"
CHANGELOG = "CHANGELOG.md"

# the regular expression semver.org gives, without build metadata
SEMVER = re.compile(
    r"^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)"
    r"(?:-((?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*)(?:\.(?:0|[1-9]\d*|\d*[a-zA-Z-][0-9a-zA-Z-]*))*))?$"
)


class Version:
    def __init__(self, text):
        m = SEMVER.match(text or "")
        if not m:
            raise ValueError("%r is not a version like 4.2.1 or 4.3.0-rc.1 (Semantic Versioning 2.0.0, no build metadata)" % text)
        self.text = text
        self.core = (int(m.group(1)), int(m.group(2)), int(m.group(3)))
        self.pre = tuple(m.group(4).split(".")) if m.group(4) else ()

    def key(self):
        # semver.org, section 11: a pre-release is below its release; numeric parts below text parts, numbers by value
        pre = tuple((0, int(p), "") if p.isdigit() else (1, 0, p) for p in self.pre)
        return (self.core, 0 if self.pre else 1, pre)

    def __lt__(self, other): return self.key() < other.key()
    def __eq__(self, other): return isinstance(other, Version) and self.key() == other.key()
    def __le__(self, other): return self.key() <= other.key()
    def __hash__(self): return hash(self.key())
    def __repr__(self): return self.text


def parse(text):
    try:
        return Version(text)
    except ValueError:
        return None


def next_cores(last):
    a, b, c = last.core
    return {(a, b, c + 1), (a, b + 1, 0), (a + 1, 0, 0)}


def step_ok(last, v):
    """v may follow the released version last: the same, or one step on."""
    if v == last:
        return True
    if v < last:
        return False
    if v.core in next_cores(last):
        return True
    return bool(last.pre) and v.core == last.core  # 4.3.0-rc.1 -> 4.3.0-rc.2 or 4.3.0


def bump(v, part):
    a, b, c = v.core
    if v.pre:  # the release of a pre-release's version comes first
        return "%d.%d.%d" % (a, b, c)
    return {"patch": "%d.%d.%d" % (a, b, c + 1), "minor": "%d.%d.0" % (a, b + 1), "major": "%d.0.0" % (a + 1)}[part]


def read(root, rel):
    with open(os.path.join(root, rel), encoding="utf-8") as f:
        return f.read()


def toc_version(root):
    m = re.search(r"^## Version:[ \t]*(\S+)[ \t]*\r?$", read(root, TOC), re.M)
    return m.group(1) if m else None


def app_version(root):
    m = re.search(r'^W\.APP_VERSION = "([^"]*)"', read(root, BASE), re.M)
    return m.group(1) if m else None


def changelog_versions(root):
    return [m.group(1).strip() for m in re.finditer(r"^## (.+)$", read(root, CHANGELOG), re.M)]


def release_tags(root):
    """(the v<version> tags, or None when the clone has no tags to go by)."""
    def git(*args):
        return subprocess.run(("git",) + args, cwd=root, capture_output=True, text=True, check=True).stdout
    if git("rev-parse", "--is-shallow-repository").strip() == "true":
        return None
    return [t[1:] for t in git("tag", "--list", "v*").split()]


def check(root=ROOT, tag=None, tags=None):
    """The problems found, as sentences (empty when all is well)."""
    bad = []
    toc, app = toc_version(root), app_version(root)
    if toc is None:
        bad.append("%s has no '## Version:' line" % TOC)
    if app is None:
        bad.append('%s has no W.APP_VERSION = "..." line' % BASE)
    if toc is not None and app is not None and toc != app:
        bad.append("%s says %s, %s says %s: they must be the same" % (TOC, toc, BASE, app))
    v = parse(toc) if toc else None
    if toc and not v:
        bad.append("%s: %s" % (TOC, str(_why(toc))))
    if v is None:
        return bad
    first = Version(FIRST)
    if v < first:
        bad.append("%s is below %s, the first version under Semantic Versioning" % (v, FIRST))

    # CHANGELOG.md
    heads = changelog_versions(root)
    if not heads or heads[0] != v.text:
        bad.append("%s: the first section must be '## %s' (it is %s)" % (CHANGELOG, v, ("'## %s'" % heads[0]) if heads else "missing"))
    prev = None
    for h in heads:
        hv = parse(h)
        if hv is None:
            bad.append("%s: '## %s' is not a version" % (CHANGELOG, h))
            continue
        if prev is not None and not hv < prev:
            bad.append("%s: '## %s' comes after '## %s': newest first, each version once" % (CHANGELOG, h, prev))
        prev = hv

    # the release tags
    if tags is None:
        tags = release_tags(root)
    if tags is None:
        bad.append("this clone is shallow, so the release tags cannot be compared: fetch them (actions/checkout with fetch-depth: 0)")
        return bad
    bad += ["the tag v%s is not a valid version: %s" % (t, _why(t)) for t in tags if parse(t) is None]
    released = sorted(x for x in (parse(t) for t in tags if t != (tag or "")[1:]) if x is not None and first <= x)
    last = released[-1] if released else None
    if last is None:
        if v.core != first.core:
            bad.append("no release under Semantic Versioning yet: the first one is %s (or a pre-release of it), not %s" % (FIRST, v))
    elif not step_ok(last, v):
        if v < last:
            bad.append("%s is below the last release %s: a version never goes back" % (v, last))
        else:
            steps = ", ".join(sorted("%d.%d.%d" % c for c in next_cores(last)))
            bad.append("%s skips versions: after %s comes %s (or a pre-release of one of them)" % (v, last, steps))

    if tag is not None:
        if tag != "v" + v.text:
            bad.append("the tag %s does not match the addon's version %s: the tag must be v%s" % (tag, v, v))
        elif last is not None and not last < v:
            bad.append("the tag %s is not newer than the release v%s" % (tag, last))
    return bad


def _why(text):
    try:
        Version(text)
        return ""
    except ValueError as e:
        return e


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("--tag", help="the tag a release is made from, v<version>")
    ap.add_argument("--next", choices=("patch", "minor", "major"), help="print the next version and change nothing")
    ap.add_argument("--root", default=ROOT)
    a = ap.parse_args(argv)
    if a.next:
        print(bump(Version(toc_version(a.root)), a.next))
        return 0
    bad = check(a.root, a.tag)
    for line in bad:
        print("::error::" + line if os.environ.get("GITHUB_ACTIONS") else "semver: " + line)
    if not bad:
        print("semver: %s is fine%s" % (toc_version(a.root), (" for the tag " + a.tag) if a.tag else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
