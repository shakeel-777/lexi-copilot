import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


@unittest.skipUnless(sys.platform == "linux" and os.environ.get("LEXI_TEST_DESKTOP"), "requires a GTK display")
class LinuxDesktopTest(unittest.TestCase):
    def test_island_launches_and_opens_copilot(self):
        import lexi
        from gi.repository import GLib

        app = lexi.LexiApp(dict(lexi.DEFAULT_CONFIG))
        errors = []

        def exercise_windows():
            try:
                copilot = app.active_window
                island = copilot.get_notch_window()
                self.assertTrue(island.get_mapped())
                copilot.expand_from_notch()
                self.assertTrue(copilot.get_mapped())
                self.assertFalse(island.get_visible())
            except Exception:
                errors.append(sys.exc_info())
            finally:
                app.quit()
            return GLib.SOURCE_REMOVE

        with tempfile.TemporaryDirectory() as root:
            with (
                patch.dict(os.environ, {"XDG_CONFIG_HOME": root}),
                patch.object(lexi, "CONFIG_FILE", Path(root) / "config.json"),
                patch.object(lexi.lexi_drop.LexiDropServer, "start_background"),
                patch.object(sys, "excepthook", side_effect=lambda *error: errors.append(error)),
            ):
                GLib.timeout_add(350, exercise_windows)
                self.assertEqual(app.run(["lexi", "--island"]), 0)
        if errors:
            _, error, traceback = errors[0]
            raise error.with_traceback(traceback)


class WindowsDesktopTest(unittest.TestCase):
    def test_island_launches_and_opens_copilot(self):
        try:
            from PySide6.QtWidgets import QApplication
        except ImportError:
            if sys.platform == "win32":
                raise
            self.skipTest("Qt Essentials is required for the Windows desktop test")

        from windows import lexi_win_island as lexi

        app = QApplication.instance() or QApplication([])
        with (
            patch.object(lexi.LexiWinDropServer, "start"),
            patch.object(lexi.DownloadSentinelWindows, "start"),
            patch.object(lexi.LexiDynamicIslandWin, "init_hotkeys"),
        ):
            island = lexi.LexiDynamicIslandWin()
        try:
            island.show()
            app.processEvents()
            self.assertTrue(island.isVisible())
            island.expand_copilot()
            app.processEvents()
            self.assertTrue(island.copilot_win.isVisible())
            self.assertFalse(island.isVisible())
            island.toggle_side_panel()
            self.assertTrue(island.copilot_win.side_panel_mode)
            island.toggle_side_panel()
            self.assertFalse(island.copilot_win.side_panel_mode)
            self.assertTrue(island.copilot_win.isVisible())
        finally:
            island.copilot_win.hide()
            island.close()
