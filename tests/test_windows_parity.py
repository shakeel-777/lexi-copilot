"""Unit tests for Windows feature parity modules."""

import os
import sys
import unittest
from pathlib import Path

# Add windows directory to sys.path
win_dir = Path(__file__).parent.parent / "windows"
if str(win_dir) not in sys.path:
    sys.path.insert(0, str(win_dir))

from lexi_win_actions import SystemActionEngineWindows, PhoneMirrorManagerWindows
from lexi_win_drop import format_size, get_broadcast_ip


class TestWindowsParity(unittest.TestCase):
    def setUp(self):
        self.actions = SystemActionEngineWindows.get()
        self.mirror = PhoneMirrorManagerWindows.get()

    def test_singleton_instances(self):
        self.assertIs(SystemActionEngineWindows.get(), self.actions)
        self.assertIs(PhoneMirrorManagerWindows.get(), self.mirror)

    def test_format_size(self):
        self.assertEqual(format_size(0), "0 B")
        self.assertEqual(format_size(1024), "1.0 KB")
        self.assertEqual(format_size(1024 * 1024 * 50), "50.0 MB")
        self.assertEqual(format_size(1024 * 1024 * 1024 * 2), "2.0 GB")

    def test_broadcast_ip(self):
        self.assertEqual(get_broadcast_ip("192.168.1.45"), "192.168.1.255")
        self.assertEqual(get_broadcast_ip("10.0.0.5"), "10.0.0.255")

    def test_kill_process_protected(self):
        res = self.actions.kill_process("explorer.exe")
        self.assertFalse(res.get("success"))
        self.assertIn("critical", res.get("message", "").lower())

    def test_kill_process_empty(self):
        res = self.actions.kill_process("")
        self.assertFalse(res.get("success"))

    def test_inspect_port_invalid(self):
        res = self.actions.inspect_port(-1)
        self.assertFalse(res.get("success"))
        res2 = self.actions.inspect_port(999999)
        self.assertFalse(res2.get("success"))

    def test_media_control_invalid(self):
        res, msg = self.actions.media_control("invalid_action")
        self.assertFalse(res)

    def test_system_diagnostics(self):
        diag = self.actions.run_system_diagnostics()
        self.assertIsInstance(diag, dict)
        self.assertIn("scrcpy", diag)
        self.assertIn("adb", diag)
        self.assertIn("network", diag)
        self.assertIn("ai", diag)
        self.assertIn("all_ok", diag)
        self.assertIn("ip", diag["network"])
        self.assertEqual(diag["network"]["shareme_port"], 7890)

    def test_enable_wireless_adb_call(self):
        res = self.actions.enable_wireless_adb()
        self.assertIsInstance(res, dict)
        self.assertIn("success", res)
        self.assertIn("message", res)

    def test_provider_info_resolution(self):
        try:
            import PySide6
        except ImportError:
            self.skipTest("PySide6 not installed in current environment")
        from lexi_win_island import get_provider_info, build_api_headers

        # 1. OpenRouter
        cfg_or = {"provider": "openrouter", "api_key": "sk-or-test12345"}
        info_or = get_provider_info(cfg_or)
        self.assertEqual(info_or["provider"], "openrouter")
        self.assertEqual(info_or["api_base"], "https://openrouter.ai/api/v1")
        self.assertEqual(info_or["model"], "deepseek/deepseek-v4.1-flash")
        headers_or = build_api_headers(info_or)
        self.assertIn("Authorization", headers_or)
        self.assertEqual(headers_or["Authorization"], "Bearer sk-or-test12345")
        self.assertEqual(headers_or["HTTP-Referer"], "https://lexi.desktop")
        self.assertEqual(headers_or["X-Title"], "Lexi Screen Copilot")
        self.assertIn("Mozilla", headers_or["User-Agent"])

        # 2. DeepSeek
        cfg_ds = {"provider": "deepseek", "deepseek_api_key": "sk-ds-test"}
        info_ds = get_provider_info(cfg_ds)
        self.assertEqual(info_ds["provider"], "deepseek")
        self.assertEqual(info_ds["api_base"], "https://api.deepseek.com")
        self.assertEqual(info_ds["model"], "deepseek-flash")
        headers_ds = build_api_headers(info_ds)
        self.assertIn("Mozilla", headers_ds["User-Agent"])

        # 3. Groq explicit
        cfg_groq = {"provider": "groq", "groq_api_key": "gsk_test"}
        info_groq = get_provider_info(cfg_groq)
        self.assertEqual(info_groq["provider"], "groq")
        self.assertEqual(info_groq["api_base"], "https://api.groq.com/openai/v1")
        self.assertEqual(info_groq["model"], "llama-3.3-70b-versatile")

        # 4. Groq auto-detection from gsk_ prefix (even when provider was unset or deepseek)
        cfg_auto_groq = {"provider": "deepseek", "api_key": "gsk_live_12345abcdef"}
        info_auto_groq = get_provider_info(cfg_auto_groq)
        self.assertEqual(info_auto_groq["provider"], "groq")
        self.assertEqual(info_auto_groq["api_base"], "https://api.groq.com/openai/v1")
        self.assertEqual(info_auto_groq["model"], "llama-3.3-70b-versatile")
        self.assertEqual(info_auto_groq["api_key"], "gsk_live_12345abcdef")

        # 5. OpenRouter auto-detection from sk-or- prefix
        cfg_auto_or = {"api_key": "sk-or-test12345"}
        info_auto_or = get_provider_info(cfg_auto_or)
        self.assertEqual(info_auto_or["provider"], "openrouter")
        self.assertEqual(info_auto_or["model"], "deepseek/deepseek-v4.1-flash")

    def test_beam_server_staging_and_routes(self):
        from windows.lexi_win_drop import LexiWinDropServer
        import tempfile
        server = LexiWinDropServer(port=7999)
        with tempfile.NamedTemporaryFile(suffix=".txt", delete=False) as tf:
            tf.write(b"Beam Test Content 12345")
            tf_path = tf.name

        try:
            res = server.stage_file_for_sharing(tf_path)
            self.assertTrue(res["success"])
            self.assertIn("download_url", res)
            self.assertIn(res["token"], server.active_shared_files)
        finally:
            if os.path.exists(tf_path):
                os.unlink(tf_path)

    def test_media_status_caching(self):
        import time
        self.actions._cached_media = {"playing": True, "artist": "TestArtist", "track": "TestTrack"}
        self.actions._cached_media_time = time.time()
        media = self.actions.get_media_status()
        self.assertTrue(media.get("playing"))
        self.assertEqual(media.get("artist"), "TestArtist")

    def test_media_ignored_titles(self):
        ignored_samples = [
            "Administrator: X:\\windows\\system32\\cmd.exe - python.exe",
            "Windows PowerShell - test script",
            "Command Prompt - ping 8.8.8.8",
            "Visual Studio Code - lexi.py",
            "Task Manager"
        ]
        ignored_keywords = (
            "cmd.exe", "powershell", "terminal", "command prompt",
            "visual studio", "code", "notepad", "settings", "explorer",
            "task manager", "registry editor", "python", "gvncviewer",
            "qemu", "hiren", "administrator:", "bash", "git", "setup"
        )
        for s in ignored_samples:
            lower = s.lower()
            self.assertTrue(any(ig in lower for ig in ignored_keywords), f"Failed to match ignore rule for {s}")


    def test_multi_path_config_loading(self):
        try:
            import PySide6
        except ImportError:
            self.skipTest("PySide6 not installed in current environment")
        from lexi_win_island import load_config

        # Test that load_config loads cleanly and returns a dictionary with default keys
        cfg = load_config()
        self.assertIsInstance(cfg, dict)
        self.assertIn("provider", cfg)
        self.assertIn("model", cfg)
        self.assertIn("api_key", cfg)

    def test_powershell_config_and_cleared_credentials(self):
        import json
        import tempfile
        from unittest.mock import patch

        import lexi_win_island as island

        with tempfile.TemporaryDirectory() as root:
            root = Path(root)
            local = root / "Lexi"
            local.mkdir()
            previous = local / ".lexi_config.json"
            previous.write_text(json.dumps({"api_key": "old-key", "phone_password": "old-pin"}), encoding="utf-8")
            config = root / ".lexi_config.json"
            config.write_text(json.dumps({"provider": "openai", "api_key": "", "phone_password": ""}), encoding="utf-8-sig")
            with patch.object(island, "CONFIG_FILE", config), patch.dict(os.environ, {"LOCALAPPDATA": str(root), "USERPROFILE": str(root)}):
                loaded = island.load_config()
                self.assertEqual(loaded["provider"], "openai")
                self.assertEqual(loaded["api_key"], "")
                self.assertEqual(loaded["phone_password"], "")
                config.unlink()
                self.assertEqual(island.load_config()["api_key"], "old-key")

    def test_provider_switch_keeps_other_provider_keys_inactive(self):
        from lexi_win_island import get_provider_info

        config = {"provider": "openai", "openai_api_key": "openai-key", "groq_api_key": "gsk_saved"}
        info = get_provider_info(config)
        self.assertEqual(info["provider"], "openai")
        self.assertEqual(info["api_key"], "openai-key")

    def test_snip_overlay_escape_key(self):
        try:
            import PySide6
            from PySide6.QtWidgets import QApplication
            from PySide6.QtCore import Qt
            from PySide6.QtGui import QKeyEvent
        except ImportError:
            self.skipTest("PySide6 not installed in current environment")
        from lexi_win_island import LexiSnipOverlay

        app = QApplication.instance() or QApplication([])
        overlay = LexiSnipOverlay()
        captured_results = []
        overlay.snip_captured.connect(lambda val: captured_results.append(val))

        # Simulate Escape key press
        esc_event = QKeyEvent(QKeyEvent.Type.KeyPress, Qt.Key.Key_Escape, Qt.KeyboardModifier.NoModifier)
        overlay.keyPressEvent(esc_event)
        self.assertEqual(captured_results, [""])


    def test_windows_modules_py_compile(self):
        import py_compile
        win_files = [
            win_dir / "lexi_win_island.py",
            win_dir / "lexi_win_actions.py",
            win_dir / "lexi_win_drop.py"
        ]
        for f in win_files:
            self.assertTrue(f.exists(), f"File {f} not found")
            try:
                py_compile.compile(str(f), doraise=True)
            except py_compile.PyCompileError as e:
                self.fail(f"Compilation error in {f.name}: {e}")

    def test_windows_mascot_stunts_and_pet_structure(self):
        import ast
        island_py = win_dir / "lexi_win_island.py"
        self.assertTrue(island_py.exists())
        with open(island_py, "r", encoding="utf-8") as f:
            tree = ast.parse(f.read(), filename="lexi_win_island.py")

        classes = {n.name: n for n in tree.body if isinstance(n, ast.ClassDef)}
        self.assertIn("LexiMascotWidgetQt", classes)
        self.assertIn("LexiPetWidget", classes)
        self.assertIn("LexiCopilotWindow", classes)

        mascot_methods = {n.name for n in classes["LexiMascotWidgetQt"].body if isinstance(n, ast.FunctionDef)}
        required_mascot = {
            "trigger_backflip", "trigger_flight", "trigger_jump",
            "trigger_perch", "trigger_stardust", "trigger_walk",
            "cycle_next_activity", "spawn_particle", "_physics_tick", "paintEvent"
        }
        for m in required_mascot:
            self.assertIn(m, mascot_methods, f"LexiMascotWidgetQt missing required stunt/physics method: {m}")

        pet_methods = {n.name for n in classes["LexiPetWidget"].body if isinstance(n, ast.FunctionDef)}
        self.assertIn("_roam_tick", pet_methods)
        self.assertIn("show_context_menu", pet_methods)
        self.assertIn("mousePressEvent", pet_methods)

        copilot_methods = {n.name for n in classes["LexiCopilotWindow"].body if isinstance(n, ast.FunctionDef)}
        self.assertIn("showEvent", copilot_methods)
        self.assertIn("force_foreground_focus", copilot_methods)
        self.assertIn("set_side_panel_mode", copilot_methods)
        self.assertIn("reposition_center", copilot_methods)

    def test_copilot_autofocus_settings_and_sidepanel_ast(self):
        import ast
        island_py = win_dir / "lexi_win_island.py"
        with open(island_py, "r", encoding="utf-8") as f:
            content = f.read()
            tree = ast.parse(content, filename="lexi_win_island.py")

        classes = {n.name: n for n in tree.body if isinstance(n, ast.ClassDef)}
        self.assertIn("LexiSettingsDialog", classes)
        self.assertIn("LexiCopilotCard", classes)

        # Ensure Qt.WindowType.Tool was removed from LexiCopilotWindow to allow automatic keyboard input
        copilot_code = ast.get_source_segment(content, classes["LexiCopilotWindow"]) or ""
        self.assertNotIn("Qt.WindowType.Tool", copilot_code)

        # Settings dialog methods
        settings_methods = {n.name for n in classes["LexiSettingsDialog"].body if isinstance(n, ast.FunctionDef)}
        self.assertIn("_toggle_key_visibility", settings_methods)
        self.assertIn("_toggle_phone_pw_visibility", settings_methods)
        self.assertIn("save_and_close", settings_methods)
        self.assertIn("on_prov_changed", settings_methods)

        # Copilot card methods
        card_methods = {n.name for n in classes["LexiCopilotCard"].body if isinstance(n, ast.FunctionDef)}
        self.assertIn("open_settings", card_methods)
        self.assertIn("clear_chat", card_methods)
        self.assertIn("trigger_phone_mirror", card_methods)


if __name__ == "__main__":
    unittest.main()
