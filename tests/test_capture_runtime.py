"""Execute the capture CMD against isolated temporary directories on Windows.

All five system tools are substituted with test doubles. No real disk, BCD,
WIM, REAgentC or reboot commands are invoked. Python is CI-only.
"""
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[1]
SOURCE = ROOT / "current" / "Payload" / "FactoryCapture.cmd"
LOADER = "{eb190ba4-56db-439c-99e8-25a904b932e6}"
RAM = "{b2646418-46d1-44f6-9792-151a6427f211}"
NATIVE = "{aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa}"
STOCK = b"stock-fixture"
FINAL = b"captured-fixture"

def put(p, content=b"fixture"):
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_bytes(content)

def mock(tool, *args):
    root = pathlib.Path(os.environ["CAPTURE_FIXTURE"])
    fail = os.environ["CAPTURE_FAIL"]
    w, r, s = (root / name for name in ("w", "r", "s"))
    if tool == "diskpart":
        name = pathlib.Path(args[1]).stem
        step = {"CaptureDiskPreflight.txt":"disk_preflight", "MapFactory.txt":"map", "HideFactory.txt":"hide",
                "VerifyFactory.txt":"verify_hide"}.get(pathlib.Path(args[1]).name)
        if step is None:
            raise RuntimeError("Unexpected DiskPart fixture: " + name)
    elif tool == "reagentc":
        if args[0] == "/setosimage":
            step = "register"
        else:
            events = (root / "events.txt").read_text()
            step = "final_info" if "register\n" in events else "before_info"
    elif tool == "imagex":
        step = "capture" if args[0] == "/capture" else "wim_info"
    elif tool == "bcdedit":
        if args[2] == "/enum":
            step = "enum_loader" if args[3] == LOADER else "enum_ram" if args[3] == RAM else "enum_after"
        elif args[2] == "/delete":
            step = "delete_loader" if args[3] == LOADER else "delete_ram"
        else:
            raise RuntimeError("Unexpected mock BCD command")
    elif tool == "wpeutil" and args == ("reboot",):
        step = "reboot"
    else:
        raise RuntimeError("Unrecognized mock command")
    with (root / "events.txt").open("a", encoding="ascii") as out:
        out.write(step + "\n")
    if fail == step:
        print("Fixture command failed:", step)
        return 7
    if step == "disk_preflight":
        print("  Disk 0    Online    128 GB    0 B")
        if fail == "usb_inserted":
            print("  Disk 1    Online    64 GB    0 B")
    elif step == "map":
        for rel in ("Windows/System32/config/SYSTEM", "Windows/System32/reagentc.exe",
                    "FactoryAutomation/Logs/sealed.flag", "FactoryAutomation/CapturePE.wim",
                    "FactoryAutomation/boot.sdi"):
            put(w / rel)
        put(w / "keep.txt", b"user data")
        put(r / "FACTORYREC.marker", b"WIN7PRO_FACTORYREC_V1")
        put(r / "RecoveryImage/install.wim", STOCK)
        put(r / "Recovery/WindowsRE/Winre.wim", b"native winre")
        put(r / "Recovery/WindowsRE/boot.sdi", b"native sdi")
        put(r / "FactoryTools/CapturePE.wim")
        put(r / "FactoryTools/boot.sdi")
        put(s / "EFI/Microsoft/Boot/BCD", b"mock BCD")
        put(root / "native-entry.txt", NATIVE.encode("ascii"))
        if fail == "unexpected_file":
            put(r / "FactoryTools/unknown.txt", b"must keep")
    elif step in ("before_info", "final_info"):
        disk = 1 if fail == "wrong_" + step else 0
        print("Windows RE enabled: 1\nSetup enabled: 1")
        print(r"WinRE.WIM directory: \\?\GLOBALROOT\device\harddisk" + str(disk) + r"\partition4\Recovery\WindowsRE")
        print(r"Setup Files: \\?\GLOBALROOT\device\harddisk" + str(disk) + r"\partition4\RecoveryImage")
    elif step == "capture":
        if "/config" not in args or "/flags" not in args:
            raise RuntimeError("Capture options missing")
        ini = pathlib.Path(args[args.index("/config") + 1]).read_text()
        if r"\FactoryAutomation" not in ini:
            raise RuntimeError("Missing WIM exclusion")
        put(pathlib.Path(args[2]), FINAL)
    elif step == "wim_info":
        print("Mock image information")
    elif step == "enum_loader":
        print(LOADER, r"\FactoryTools\CapturePE.wim")
    elif step == "enum_ram":
        print(RAM, r"\FactoryTools\boot.sdi")
    elif step == "enum_after":
        print(NATIVE)
        if fail == "stale_bcd":
            print(LOADER)
    elif step == "verify_hide":
        print("de94bba4-06d1-4d40-a16a-bfd50179d6ac")
        print("0x8000000000000001" if fail != "wrong_attributes" else "0x0")
    print("Fixture:", step)
    return 0

class CaptureFixture(unittest.TestCase):
    def run_fixture(self, scenario="", expected=0):
        with tempfile.TemporaryDirectory(prefix="win7-capture-") as tmp:
            root = pathlib.Path(tmp)
            if any(c in str(root) for c in " &%!()"):
                self.fail("Fixture needs a simple temporary path; refusing unsafe rewrite")
            for name in ("imagex.exe", "bcdedit.exe", "fc.exe"):
                put(root / "x/Windows/System32" / name)
            script = SOURCE.read_text(encoding="ascii")
            # Replace every native invocation before redirecting drive paths.
            replacements = {
                r"W:\Windows\System32\reagentc.exe ": "reagentc",
                r"X:\Windows\System32\imagex.exe ": "imagex",
                "diskpart ": "diskpart",
                "bcdedit ": "bcdedit",
                "wpeutil ": "wpeutil",
            }
            count = 0
            for prefix, tool in replacements.items():
                script, n = re.subn(r"(?m)^" + re.escape(prefix),
                                    lambda _: 'call "%~dp0mock.cmd" ' + tool + " ", script)
                self.assertGreater(n, 0, prefix)
                count += n
            self.assertEqual(count, 15, "Review native command inventory after source changes")
            # Fail closed if a direct native invocation remains.
            self.assertNotRegex(script.lower(), r"(?m)^\s*(?:[a-z]:\\[^ \r\n]+\\)?(?:diskpart|bcdedit|imagex|reagentc|wpeutil|shutdown|format)(?:\.exe)?\s")
            script = re.sub(r"(?i)\b([XWRS]):\\", lambda m: str(root / m[1].lower()) + "\\", script)
            script = script.replace("\npause\ncmd.exe\n", "\nrem fixture skips interactive failure shell\n")
            self.assertNotIn("\npause\n", script)
            self.assertNotIn("\ncmd.exe\n", script)
            put(root / "capture.cmd", script.replace("\n", "\r\n").encode("ascii"))
            wrapper = '@echo off\r\n"%CAPTURE_PYTHON%" "%CAPTURE_TEST%" --mock %*\r\nexit /b %errorlevel%\r\n'
            put(root / "mock.cmd", wrapper.encode("ascii"))
            put(root / "events.txt", b"")
            env = dict(os.environ, CAPTURE_FIXTURE=str(root), CAPTURE_FAIL=scenario,
                       CAPTURE_PYTHON=sys.executable, CAPTURE_TEST=str(pathlib.Path(__file__).resolve()))
            result = subprocess.run([os.environ["ComSpec"], "/d", "/c", str(root / "capture.cmd")],
                                    env=env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                    text=True, errors="replace", timeout=90)
            events = (root / "events.txt").read_text().splitlines()
            self.assertEqual(result.returncode, expected, result.stdout + "\n" + repr(events))
            r = root / "r"
            w = root / "w"
            if r.exists():
                self.assertEqual((r / "Recovery/WindowsRE/Winre.wim").read_bytes(), b"native winre")
                self.assertEqual((r / "Recovery/WindowsRE/boot.sdi").read_bytes(), b"native sdi")
                self.assertEqual((w / "keep.txt").read_bytes(), b"user data")
                self.assertEqual((root / "native-entry.txt").read_text(), NATIVE)
            if expected == 0:
                self.assertEqual(events, ["disk_preflight", "map", "before_info", "capture", "wim_info", "register",
                                          "final_info", "enum_loader", "enum_ram", "delete_loader",
                                          "delete_ram", "enum_after", "hide", "verify_hide", "reboot"])
                self.assertEqual((r / "RecoveryImage/install.wim").read_bytes(), FINAL)
                self.assertEqual(sorted(p.name for p in r.iterdir()), ["Recovery", "RecoveryImage"])
                self.assertFalse((w / "FactoryAutomation/CapturePE.wim").exists())
                self.assertTrue((w / "FactoryAutomation/Logs/FinalCapture/VerifyFactory.log").exists())
            else:
                self.assertIn("FACTORY CAPTURE STOPPED", result.stdout)
                if scenario != "reboot":
                    self.assertNotIn("reboot", events)
                if scenario not in ("hide", "verify_hide", "wrong_attributes", "reboot"):
                    self.assertNotIn("hide", events)
                if scenario in ("before_info", "wrong_before_info", "capture", "wim_info"):
                    self.assertEqual((r / "RecoveryImage/install.wim").read_bytes(), STOCK)
                if scenario in ("register", "final_info", "wrong_final_info"):
                    self.assertEqual((r / "RecoveryImage/install.stock.wim").read_bytes(), STOCK)
                    self.assertTrue((r / "FactoryTools/CapturePE.wim").exists())
                if scenario == "unexpected_file":
                    self.assertEqual((r / "FactoryTools/unknown.txt").read_bytes(), b"must keep")
            return events

    def test_success(self):
        self.run_fixture()

    def test_failure_paths(self):
        for scenario in ("disk_preflight", "usb_inserted", "map", "before_info", "wrong_before_info", "capture", "wim_info",
                         "register", "final_info", "wrong_final_info", "enum_loader", "enum_ram",
                         "delete_loader", "delete_ram", "enum_after", "stale_bcd", "unexpected_file",
                         "hide", "verify_hide", "wrong_attributes", "reboot"):
            with self.subTest(scenario=scenario):
                self.run_fixture(scenario, 1)

if __name__ == "__main__":
    if len(sys.argv) > 1 and sys.argv[1] == "--mock":
        sys.exit(mock(*sys.argv[2:]))
    if os.name != "nt":
        raise SystemExit("Windows runner required")
    unittest.main(verbosity=2)
