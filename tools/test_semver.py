#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Tests of tools/semver.py, Wuber2.0's version rules (Semantic Versioning 2.0.0 from 4.2.1 on).

    python3 tools/test_semver.py
    python -m pytest tools/test_semver.py
"""
import importlib.util
import os
import shutil
import subprocess
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("semver", os.path.join(HERE, "semver.py"))
S = importlib.util.module_from_spec(spec)
spec.loader.exec_module(S)

GIT_ENV = dict(os.environ, GIT_AUTHOR_NAME="test", GIT_AUTHOR_EMAIL="test@example.invalid",
               GIT_COMMITTER_NAME="test", GIT_COMMITTER_EMAIL="test@example.invalid")


class Tree:
    """A small tree with the three files the rules read, in a git repository of its own."""

    def __init__(self, toc="4.2.1", app=None, changelog=None, tags=()):
        self.root = tempfile.mkdtemp(prefix="semver-test-")
        self.write(toc, app, changelog)
        self.git("init", "-q")
        self.git("add", "-A")
        self.git("commit", "-qm", "tree")
        for t in tags:
            self.git("tag", t)

    def write(self, toc, app=None, changelog=None):
        app = toc if app is None else app
        changelog = ["## %s" % toc, "## 0.0.5"] if changelog is None else changelog
        os.makedirs(os.path.join(self.root, "Wuber2", "Core"), exist_ok=True)
        with open(os.path.join(self.root, S.TOC), "w") as f:
            f.write("## Interface: 11508\n## Title: Wuber2.0\n## Version: %s\n" % toc)
        with open(os.path.join(self.root, S.BASE), "w") as f:
            f.write('local _, W = ...\nW.APP_VERSION = "%s"\n' % app)
        with open(os.path.join(self.root, S.CHANGELOG), "w") as f:
            f.write("# Changelog\n\nSome words.\n\n" + "\n\nText.\n\n".join(changelog) + "\n")

    def git(self, *args):
        subprocess.run(("git",) + args, cwd=self.root, env=GIT_ENV, check=True, capture_output=True)

    def check(self, tag=None):
        return S.check(self.root, tag)

    def close(self):
        shutil.rmtree(self.root, ignore_errors=True)


class VersionTest(unittest.TestCase):
    def test_valid_and_invalid(self):
        for ok in ("4.2.1", "0.0.0", "10.20.30", "4.3.0-rc.1", "1.0.0-alpha.beta.1", "1.0.0-0.3.7"):
            self.assertIsNotNone(S.parse(ok), ok)
        for bad in ("4.2", "v4.2.1", "04.2.1", "4.2.1-", "4.2.1-01", "4.2.1+build.5", "4.2.1.0", "", "4.2.x"):
            self.assertIsNone(S.parse(bad), bad)

    def test_precedence_as_semver_org_orders_it(self):
        order = ["1.0.0-alpha", "1.0.0-alpha.1", "1.0.0-alpha.beta", "1.0.0-beta", "1.0.0-beta.2", "1.0.0-beta.11",
                 "1.0.0-rc.1", "1.0.0", "2.0.0", "2.1.0", "2.1.1"]
        vs = [S.Version(t) for t in order]
        self.assertEqual(sorted(reversed(vs)), vs)

    def test_steps(self):
        last = S.Version("4.2.1")
        for ok in ("4.2.1", "4.2.2", "4.3.0", "5.0.0", "4.3.0-rc.1", "5.0.0-beta"):
            self.assertTrue(S.step_ok(last, S.Version(ok)), ok)
        for bad in ("4.2.0", "4.2.3", "4.4.0", "4.3.1", "6.0.0", "5.1.0", "4.2.1-rc.1"):
            self.assertFalse(S.step_ok(last, S.Version(bad)), bad)
        rc = S.Version("4.3.0-rc.1")
        for ok in ("4.3.0-rc.2", "4.3.0", "4.3.1", "4.4.0", "5.0.0"):
            self.assertTrue(S.step_ok(rc, S.Version(ok)), ok)
        self.assertFalse(S.step_ok(rc, S.Version("4.3.0-beta")))

    def test_next(self):
        v = S.Version("4.2.1")
        self.assertEqual([S.bump(v, p) for p in ("patch", "minor", "major")], ["4.2.2", "4.3.0", "5.0.0"])
        self.assertEqual(S.bump(S.Version("4.3.0-rc.1"), "patch"), "4.3.0")


class TreeTest(unittest.TestCase):
    def tree(self, *a, **k):
        t = Tree(*a, **k)
        self.addCleanup(t.close)
        return t

    def test_the_first_version_under_the_rules(self):
        self.assertEqual(self.tree("4.2.1", tags=["v0.0.4", "v0.0.5"]).check(), [])
        self.assertEqual(self.tree("4.2.1", tags=["v0.0.5"]).check("v4.2.1"), [])
        self.assertTrue(self.tree("4.2.2", tags=["v0.0.5"]).check(), "4.2.1 comes first")
        self.assertTrue(self.tree("0.0.6", tags=["v0.0.5"]).check(), "below 4.2.1")

    def test_the_repository_itself_passes(self):
        # the real tree, with its real tags (skipped in a shallow clone, where the tags are not there)
        tags = S.release_tags(S.ROOT)
        if tags is None:
            self.skipTest("shallow clone")
        self.assertEqual(S.check(S.ROOT), [])

    def test_toc_and_app_version_agree(self):
        found = self.tree("4.2.2", app="4.2.1", tags=["v4.2.1"]).check()
        self.assertTrue(any("must be the same" in p for p in found), found)

    def test_one_step_after_the_last_release(self):
        self.assertEqual(self.tree("4.2.1", tags=["v4.2.1"]).check(), [], "still the released version: fine")
        self.assertEqual(self.tree("4.3.0", changelog=["## 4.3.0", "## 4.2.1"], tags=["v4.2.1"]).check(), [])
        skipped = self.tree("4.2.3", changelog=["## 4.2.3", "## 4.2.1"], tags=["v4.2.1"]).check()
        self.assertTrue(any("skips versions" in p for p in skipped), skipped)
        back = self.tree("4.2.1", tags=["v4.2.1", "v4.2.2"]).check()
        self.assertTrue(any("never goes back" in p for p in back), back)

    def test_the_changelog_starts_with_the_version_newest_first(self):
        missing = self.tree("4.2.2", changelog=["## 4.2.1"], tags=["v4.2.1"]).check()
        self.assertTrue(any("first section must be '## 4.2.2'" in p for p in missing), missing)
        order = self.tree("4.2.2", changelog=["## 4.2.2", "## 0.0.5", "## 4.2.1"], tags=["v4.2.1"]).check()
        self.assertTrue(any("newest first" in p for p in order), order)
        word = self.tree("4.2.2", changelog=["## 4.2.2", "## Unreleased"], tags=["v4.2.1"]).check()
        self.assertTrue(any("is not a version" in p for p in word), word)

    def test_a_release_tag(self):
        t = self.tree("4.2.2", changelog=["## 4.2.2", "## 4.2.1"], tags=["v4.2.1"])
        self.assertEqual(t.check("v4.2.2"), [])
        self.assertTrue(any("does not match" in p for p in t.check("v4.2.3")))
        t.git("tag", "v4.2.2")
        self.assertEqual(t.check("v4.2.2"), [], "the release's own tag, pushed before the workflow runs")
        again = self.tree("4.2.1", tags=["v4.2.1", "v4.2.2"]).check("v4.2.1")
        self.assertTrue(again, "an old version is never released again after a newer one")

    def test_a_bad_tag_is_named(self):
        found = self.tree("4.2.1", tags=["v4.2", "v0.0.5"]).check()
        self.assertTrue(any("v4.2 is not a valid version" in p for p in found), found)

    def test_a_shallow_clone_is_refused(self):
        src = self.tree("4.2.1", tags=["v4.2.1"])
        dst = tempfile.mkdtemp(prefix="semver-shallow-")
        self.addCleanup(shutil.rmtree, dst, True)
        subprocess.run(["git", "clone", "-q", "--depth", "1", "file://" + src.root, dst], check=True, capture_output=True)
        found = S.check(dst)
        self.assertTrue(any("shallow" in p for p in found), found)


if __name__ == "__main__":
    unittest.main()
