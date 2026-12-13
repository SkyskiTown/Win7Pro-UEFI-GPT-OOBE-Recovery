"""Execute partition preparation CMD in isolated directories.
DiskPart is always replaced by an inert command double. No real disk operations.
"""
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import unittest

SOURCE = pathlib.Path(__file__).resolve().parents[1] / "current/Payload/PrepareFactoryDisk.cmd"
COMMANDS = ["select disk 0", "clean", "convert gpt", "create partition efi size=100",
            "format quick fs=fat32 label=System", "create partition msr size=128",
            "create partition primary", "format quick fs=ntfs label=Windows",
            "shrink desired=32768 minimum=32768", "create partition primary size=32768",
            "format quick fs=ntfs label=FACTORYREC", "list partition"]

def mock(*args):
    root = pathlib.Path(os.environ["DISK_FIXTURE"])
    case = os.environ["DISK_CASE"]
    assert args[0] == "/s" and len(args) == 2
    path = pathlib.Path(args[1])
    assert path.parent == root / "x"
    lines = [line.strip() for line in path.read_text().splitlines() if line.strip()]
    phase = {"FactoryDiskPreflight.txt":"list", "FactoryDiskDetail.txt":"detail", "FactoryUSBDetail.txt":"usb_detail",
             "FactoryDisk.txt":"prepare"}[path.name]
    with (root / "events.txt").open("a") as f:
        f.write(phase + "\n")
    if phase == "list":
        assert lines == ["list disk"]
        if case == "list_failure":
            return 7
        if case == "no_disk":
            print("Disk ###  Status  Size")
        elif case == "wrong_disk":
            print("  Disk 1    Online    64 GB    0 B")
        elif case == "single":
            print("  Disk 0    Online    128 GB    0 B")
        elif case == "multi":
            print("  Disk 0    Online    128 GB    0 B\n  Disk 1    Online    64 GB    0 B\n  Disk 2    Online    128 GB    0 B")
        elif case == "wrong_pair":
            print("  Disk 0    Online    128 GB    0 B\n  Disk 2    Online    64 GB    0 B")
        elif case == "star_disk":
            print("* Disk 0    Online    128 GB    0 B\n  Disk 1    Online    64 GB    0 B")
        else:
            print("  Disk 0    Online    128 GB    0 B\n* Disk 1    Online    64 GB    0 B")
    elif phase == "detail":
        assert lines == ["select disk 0", "detail disk"]
        if case == "detail_failure":
            return 7
        print("Type   : " + {"usb":"USB", "unknown_bus":"Unknown", "raid":"RAID",
                            "scsi":"SCSI", "ata":"ATA"}.get(case,"SATA"))
    elif phase == "usb_detail":
        assert lines == ["select disk 1", "detail disk"]
        if case == "usb_detail_failure":
            return 7
        print("Type   : " + ("SATA" if case == "second_internal" else "USB"))
        letter = "Z" if case == "wrong_media" else root.drive[0]
        print("  Volume 3     " + letter + "    WIN7USB      FAT32  Removable  64 GB")
    else:
        assert lines == COMMANDS, repr(lines)
        assert (root / "x/FactoryDisk.started").is_file()
        if case == "prepare_failure":
            return 7
        print("Mock partition preparation complete")
    return 0

class PrepareDiskFixture(unittest.TestCase):
    def run_case(self, case, success, expected):
        with tempfile.TemporaryDirectory(prefix="win7-disk-") as tmp:
            root = pathlib.Path(tmp)
            self.assertFalse(any(c in str(root) for c in " &%!()"))
            x = root / "x"
            (x / "Windows/Panther").mkdir(parents=True)
            (root / "sources").mkdir()
            if case != "missing_marker":
                (root / "Win7MergedDisc.tag").write_text("fixture")
            if case != "missing_wim":
                (root / "sources/install.wim").write_text("fixture")
            if case != "missing_log":
                report = "Callback_BootEnvironmentDetect: Detected boot environment: "
                report += "BIOS" if case == "bios" else "UEFI"
                if case == "ambiguous":
                    report += "\nCallback_BootEnvironmentDetect: Detected boot environment: BIOS"
                (x / "Windows/Panther/setupact.log").write_text(report)
            if case == "already_started":
                (x / "FactoryDisk.started").write_text("fixture")
            (root / "events.txt").write_text("")
            source = SOURCE.read_text(encoding="ascii")
            source, count = re.subn(r"(?m)^diskpart /s ", 'call "%~dp0mock.cmd" /s ', source)
            self.assertEqual(count, 4)
            self.assertNotRegex(source.lower(), r"(?m)^\s*(?:diskpart|clean|format|shutdown)(?:\.exe)?\s")
            source = source.replace("X:\\", str(x) + "\\")
            self.assertIn("\npause\ngoto FAIL\n", source)
            source = source.replace("\npause\ngoto FAIL\n", "\nexit /b 1\n")
            (root / "prepare.cmd").write_bytes(source.replace("\n","\r\n").encode("ascii"))
            (root / "mock.cmd").write_bytes(b'@echo off\r\n"%DISK_PYTHON%" "%DISK_TEST%" --mock %*\r\nexit /b %errorlevel%\r\n')
            env = dict(os.environ, SystemDrive="C:" if case == "not_pe" else "X:",
                       DISK_FIXTURE=str(root), DISK_CASE=case, DISK_PYTHON=sys.executable,
                       DISK_TEST=str(pathlib.Path(__file__).resolve()))
            proc = subprocess.run([os.environ["ComSpec"],"/d","/c",str(root/"prepare.cmd")],
                                  env=env,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,
                                  text=True,errors="replace",timeout=30)
            events = (root / "events.txt").read_text().splitlines()
            self.assertEqual(proc.returncode,0 if success else 1,proc.stdout)
            self.assertEqual(events,expected,proc.stdout)
            self.assertEqual((x / "FactoryDisk.ready").exists(), success)
            if "prepare" not in expected and case != "already_started":
                self.assertFalse((x / "FactoryDisk.started").exists())

    def test_cases(self):
        for case in ("success","star_disk","raid","scsi","ata"):
            with self.subTest(case=case):
                self.run_case(case,True,["list","detail","usb_detail","prepare"])
        for case in ("not_pe","missing_marker","missing_wim","missing_log","bios","ambiguous","already_started"):
            with self.subTest(case=case):
                self.run_case(case,False,[])
        for case in ("list_failure","no_disk","wrong_disk","single","multi","wrong_pair"):
            with self.subTest(case=case):
                self.run_case(case,False,["list"])
        for case in ("detail_failure","usb","unknown_bus"):
            with self.subTest(case=case):
                self.run_case(case,False,["list","detail"])
        for case in ("usb_detail_failure","second_internal","wrong_media"):
            with self.subTest(case=case):
                self.run_case(case,False,["list","detail","usb_detail"])
        self.run_case("prepare_failure",False,["list","detail","usb_detail","prepare"])

if __name__ == "__main__":
    if len(sys.argv)>1 and sys.argv[1]=="--mock":
        sys.exit(mock(*sys.argv[2:]))
    if os.name!="nt":
        raise SystemExit("Windows runner required")
    unittest.main(verbosity=2)
