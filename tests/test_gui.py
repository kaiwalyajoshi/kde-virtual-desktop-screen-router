#!/usr/bin/python3
"""Unit tests for contents/screen-router-gui backend logic."""

from __future__ import annotations

import importlib.machinery
import importlib.util
import json
import pathlib
import tempfile
import unittest
from unittest import mock

GUI_PATH = pathlib.Path(__file__).resolve().parent.parent / "contents" / "screen-router-gui"
LOADER = importlib.machinery.SourceFileLoader("sr_gui", str(GUI_PATH))
SPEC = importlib.util.spec_from_loader("sr_gui", LOADER)
sr_gui = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(sr_gui)


class TestMonitorParsing(unittest.TestCase):
    def test_get_monitors_json_sorted_left_to_right(self) -> None:
        payload = {
            "outputs": [
                {
                    "id": 1, "name": "DP-1", "connected": True, "enabled": True,
                    "pos": {"x": 6400, "y": 0}, "size": {"width": 3840, "height": 2160},
                    "priority": 3, "scale": 1.0, "currentModeId": "2",
                    "modes": [{"id": "2", "refreshRate": 120.0}],
                },
                {
                    "id": 4, "name": "DISCONNECTED", "connected": False, "enabled": False,
                    "pos": {"x": 0, "y": 0}, "size": {"width": 1920, "height": 1080},
                },
                {
                    "id": 3, "name": "eDP-1", "connected": True, "enabled": True,
                    "pos": {"x": 0, "y": 540}, "size": {"width": 2560, "height": 1600},
                    "priority": 1, "scale": 1.0, "currentModeId": "105",
                    "modes": [{"id": "105", "refreshRate": 59.99}],
                },
                {
                    "id": 2, "name": "HDMI-A-1", "connected": True, "enabled": True,
                    "pos": {"x": 2560, "y": 0}, "size": {"width": 3840, "height": 2160},
                    "priority": 2, "scale": 1.0, "currentModeId": "48",
                    "modes": [{"id": "48", "refreshRate": 120.0}],
                },
            ]
        }
        with mock.patch.object(sr_gui, "run_cmd", return_value=(0, json.dumps(payload), "")):
            mons = sr_gui.get_monitors()
        self.assertEqual([m["name"] for m in mons], ["eDP-1", "HDMI-A-1", "DP-1"])
        self.assertEqual(mons[0]["rate"], 59.99)

    def test_get_monitors_text_fallback_with_ansi(self) -> None:
        text = """\x1b[01;32mOutput: 1 DP-1 uuid\x1b[0m
\tenabled
\tconnected
\tpriority 3
\tModes:  2:3840x2160@120.00*
\tGeometry: 6400,0 3840x2160
\tScale: 1
Output: 3 eDP-1 uuid2
\tenabled
\tconnected
\tpriority 1
\tModes:  105:2560x1600@59.99*
\tGeometry: 0,540 2560x1600
\tScale: 1
"""
        def fake_cmd(args: list[str]) -> tuple[int, str, str]:
            if args == ["kscreen-doctor", "-j"]:
                return (1, "", "unsupported")
            return (0, text, "")

        with mock.patch.object(sr_gui, "run_cmd", side_effect=fake_cmd):
            mons = sr_gui.get_monitors()
        self.assertEqual([m["name"] for m in mons], ["eDP-1", "DP-1"])
        self.assertEqual(mons[0]["width"], 2560)
        self.assertEqual(mons[1]["rate"], 120.0)


class TestVirtualDesktopParsing(unittest.TestCase):
    def test_gdbus_uint32_only_on_first_tuple(self) -> None:
        # Regression test: gdbus only annotates `uint32` on the first tuple
        sample = (
            "(<[(uint32 0, 'id-1', 'Desktop 1'), "
            "(1, 'id-2', 'Work\\'s Desk'), "
            "(2, 'id-3', 'Desktop 3')]>,)\n"
        )
        with mock.patch.object(sr_gui, "run_cmd", return_value=(0, sample, "")):
            desks = sr_gui.get_virtual_desktops()
        self.assertEqual(len(desks), 3)
        self.assertEqual(desks[0]["name"], "Desktop 1")
        self.assertEqual(desks[1]["name"], "Work's Desk")
        self.assertEqual(desks[2]["position"], 2)

    def test_kwinrc_fallback_when_dbus_unavailable(self) -> None:
        kv = {
            ("kwinrc", "Desktops", "Number"): "2",
            ("kwinrc", "Desktops", "Id_1"): "u1",
            ("kwinrc", "Desktops", "Name_1"): "One",
            ("kwinrc", "Desktops", "Id_2"): "u2",
            ("kwinrc", "Desktops", "Name_2"): "Two",
        }
        with mock.patch.object(sr_gui, "run_cmd", return_value=(1, "", "no dbus")), \
             mock.patch.object(sr_gui, "kread", side_effect=lambda f, g, k, d="": kv.get((f, g, k), d)):
            desks = sr_gui.get_virtual_desktops()
        self.assertEqual([d["name"] for d in desks], ["One", "Two"])


class TestMappingHelpers(unittest.TestCase):
    def test_parse_and_format_map(self) -> None:
        parsed = sr_gui.parse_desktop_screen_map(" 1 = eDP-1, bad, 0=skip, 3=DP-1, 2=HDMI-A-1 ")
        self.assertEqual(parsed, {1: "eDP-1", 2: "HDMI-A-1", 3: "DP-1"})
        self.assertEqual(sr_gui.format_desktop_screen_map(parsed), "1=eDP-1,2=HDMI-A-1,3=DP-1")


class TestShortcutsAndConflicts(unittest.TestCase):
    def test_normalize_shortcut_aliases(self) -> None:
        self.assertEqual(sr_gui.normalize_shortcut("Ctrl+Shift+1"), sr_gui.normalize_shortcut("Ctrl+!"))
        self.assertEqual(sr_gui.normalize_shortcut("shift+ctrl+2"), sr_gui.normalize_shortcut("Ctrl+@"))
        self.assertEqual(sr_gui.normalize_shortcut("ctrl+meta+s"), sr_gui.normalize_shortcut("Meta+Ctrl+S"))
        self.assertEqual(sr_gui.normalize_shortcut("none"), "")

    def test_read_and_find_conflicts_with_colons_and_nested_groups(self) -> None:
        # Regression test: colons in action keys, nested [services][...], and literal \\t
        rc_text = (
            "[kwin]\n"
            "_k_friendly_name=KWin\n"
            "Switch to Desktop 1=Ctrl+1\\tCtrl+Num+End,Ctrl+F1,Switch to Desktop 1\n"
            "Window to Desktop 1=Ctrl+!,none,Window to Desktop 1\n"
            "VirtualDesktopScreenRouter: Switch to Desktop 1=Ctrl+1,none,Screen Router: Switch to Desktop 1\n"
            "VirtualDesktopScreenRouter: Switch to Desktop 2=Ctrl+2,none,Screen Router: Switch to Desktop 2\n"
            "StackletScratchpad=Meta+S,none,Stacklet\n"
            "[services][org.kde.krunner.desktop]\n"
            "_launch=Alt+D\\tAlt+F2\n"
        )
        with tempfile.TemporaryDirectory() as td:
            rc_path = pathlib.Path(td) / "kglobalshortcutsrc"
            rc_path.write_text(rc_text, encoding="utf-8")
            with mock.patch.object(sr_gui, "SHORTCUTS_FILE", rc_path):
                idx = sr_gui.read_all_global_shortcuts()
                self.assertIn("Alt+D", idx)
                self.assertEqual(idx["Alt+D"][0]["section"], "services][org.kde.krunner.desktop")
                self.assertIn("Ctrl+Num+End", idx)

                conflicts = sr_gui.find_conflicts([
                    ("VirtualDesktopScreenRouter: Switch to Desktop 1", "Jump 1", "Ctrl+1"),
                    ("VirtualDesktopScreenRouter: Window to Desktop 1", "Move 1", "Ctrl+Shift+1"),
                    ("VirtualDesktopScreenRouter: Switch to Desktop 2", "Jump 2", "Ctrl+2"),
                    ("VirtualDesktopScreenRouter: Switch to Desktop 3", "Jump 3", "Meta+S"),
                    ("VirtualDesktopScreenRouter: Switch to Desktop 4", "Jump 4", "Ctrl+9"),
                    ("VirtualDesktopScreenRouter: Switch to Desktop 5", "Jump 5", "Ctrl+9"),
                ])
                self.assertIn("VirtualDesktopScreenRouter: Switch to Desktop 1", conflicts)
                self.assertIn("VirtualDesktopScreenRouter: Window to Desktop 1", conflicts)
                self.assertNotIn("VirtualDesktopScreenRouter: Switch to Desktop 2", conflicts)
                self.assertIn("VirtualDesktopScreenRouter: Switch to Desktop 3", conflicts)
                # Internal duplicate
                self.assertTrue(any(c.get("internal") for c in conflicts["VirtualDesktopScreenRouter: Switch to Desktop 4"]))

    def test_kwrite_splits_nested_groups(self) -> None:
        recorded: list[list[str]] = []

        def fake_cmd(args: list[str]) -> tuple[int, str, str]:
            recorded.append(args)
            return (0, "", "")

        with mock.patch.object(sr_gui, "run_cmd", side_effect=fake_cmd):
            sr_gui.kwrite("kglobalshortcutsrc", "services][org.kde.krunner.desktop", "_launch", "none")
        self.assertEqual(
            recorded[0],
            ["kwriteconfig6", "--file", "kglobalshortcutsrc", "--group", "services", "--group", "org.kde.krunner.desktop", "--key", "_launch", "none"],
        )


class TestSnapshots(unittest.TestCase):
    def test_create_list_no_overwrite_and_restore(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            state_dir = pathlib.Path(td)
            backups_dir = state_dir / "backups"
            latest_link = backups_dir / "latest"

            writes: list[tuple[str, str, str, str | None]] = []
            created: list[tuple[int, str]] = []
            removed: list[str] = []
            renamed: list[tuple[str, str]] = []

            def fake_kread(f: str, g: str, k: str, d: str = "") -> str:
                if (g, k) == ("Desktops", "PerOutputVirtualDesktops"):
                    return "__UNSET__"
                if (g, k) == ("Windows", "PerOutputVirtualDesktops"):
                    return "__UNSET__"
                if (g, k) == ("Desktops", "Rows"):
                    return "1"
                return f"Ctrl+1,Ctrl+F1,{k}" if "Switch" in k else ""

            with mock.patch.object(sr_gui, "STATE_DIR", state_dir), \
                 mock.patch.object(sr_gui, "BACKUPS_DIR", backups_dir), \
                 mock.patch.object(sr_gui, "LATEST_LINK", latest_link), \
                 mock.patch.object(sr_gui, "kread", side_effect=fake_kread), \
                 mock.patch.object(sr_gui, "kwrite", side_effect=lambda f, g, k, v: writes.append((f, g, k, v)) or True), \
                 mock.patch.object(sr_gui, "reconfigure_kwin"), \
                 mock.patch.object(sr_gui, "get_virtual_desktops", return_value=[{"position": 0, "id": "d1", "name": "Desktop 1"}]), \
                 mock.patch.object(sr_gui, "create_virtual_desktop", side_effect=lambda p, n: created.append((p, n)) or (True, "")), \
                 mock.patch.object(sr_gui, "remove_virtual_desktop", side_effect=lambda i: removed.append(i) or (True, "")), \
                 mock.patch.object(sr_gui, "rename_virtual_desktop", side_effect=lambda i, n: renamed.append((i, n)) or (True, "")):

                snap1 = sr_gui.create_snapshot(reason="test-1")
                snap2 = sr_gui.create_snapshot(reason="test-2")
                self.assertNotEqual(snap1, snap2)
                self.assertTrue(snap1.exists() and snap2.exists())

                snaps = sr_gui.list_snapshots()
                self.assertEqual(len(snaps), 2)
                self.assertEqual(snaps[0]["id"], snap2.name)
                self.assertTrue(snaps[0]["is_latest"])
                self.assertFalse(snaps[1]["is_latest"])

                # Simulate drift: d1 renamed, d2 added
                with mock.patch.object(
                    sr_gui,
                    "get_virtual_desktops",
                    side_effect=[
                        [{"position": 0, "id": "d1", "name": "Renamed"}, {"position": 1, "id": "d2", "name": "Extra"}],
                        [{"position": 0, "id": "d1", "name": "Desktop 1"}, {"position": 1, "id": "d2", "name": "Extra"}],
                    ],
                ):
                    restored = sr_gui.restore_snapshot(snap1)

                self.assertIn("shortcuts", restored)
                self.assertIn("PerOutputVirtualDesktops", restored)
                self.assertEqual(renamed, [("d1", "Desktop 1")])
                self.assertEqual(removed, ["d2"])
                self.assertIn(("kwinrc", "Desktops", "PerOutputVirtualDesktops", None), writes)


if __name__ == "__main__":
    unittest.main(verbosity=2)
