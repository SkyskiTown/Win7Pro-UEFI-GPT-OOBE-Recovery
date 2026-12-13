"""Windows CMD integration smoke tests for the staging verifier only.

Runs safe file-existence checks under cmd.exe; never invokes DiskPart, ImageX
or the factory-installation flow. Uses a synthetic C:\Win7UltraISO_Additions.
"""
import os
import pathlib
import shutil
import subprocess
import sys
import unittest

if os.name != "nt":
    raise SystemExit("Windows runner required")

ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPT = ROOT / "current" / "Build" / "01_Verify_Staging_For_UltraISO.cmd"
STAGE = pathlib.Path(r"C:\Win7UltraISO_Additions")
OEM = STAGE / "sources" / "$OEM$" / "$1" / "FactoryAutomation"
CORE = ["CapturePE.wim", "boot.sdi", "AuditInitialize.ps1", "ContinueAfterDrivers.ps1",
        "AuditStart.cmd", "Continue_After_Drivers.cmd", "OOBE_Unattend.xml", "imagex.exe"]


def make_fixture(entry="StartCD.exe"):
    (STAGE / "AIK" / entry).parent.mkdir(parents=True, exist_ok=True)
    (STAGE / "AIK" / entry).write_bytes(b"mock installer")
    OEM.mkdir(parents=True, exist_ok=True)
    for name in CORE:
        (OEM / name).write_bytes(b"fixture")
    (STAGE / "Autounattend.xml").write_text("<mock/>", encoding="ascii")
    (STAGE / "PrepareFactoryDisk.cmd").write_text("rem mock, never executed", encoding="ascii")
    (STAGE / "Win7MergedDisc.tag").write_text("mock", encoding="ascii")
    (STAGE / "FactoryNative").mkdir()
    for name in ("findstr.exe", "fc.exe"):
        (STAGE / "FactoryNative" / name).write_bytes(b"fixture")


def run_verifier():
    r = subprocess.run(["cmd.exe", "/d", "/c", str(SCRIPT)],
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       text=True, timeout=25)
    return (r.returncode, r.stdout)


class StagingBatch(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if STAGE.exists():
            raise RuntimeError("Refusing to delete existing staging directory: " + str(STAGE))

    def tearDown(self):
        if STAGE.exists():
            shutil.rmtree(STAGE)

    def test_missing_directory_fails(self):
        code, output = run_verifier()
        self.assertNotEqual(code, 0, output)

    def test_entry_variants_pass(self):
        for entry in ("StartCD.exe", r"x64\StartCD.exe", "wAIKAMD64.msi",
                      r"x64\wAIKAMD64.msi", r"amd64\wAIKAMD64.msi"):
            with self.subTest(entry=entry):
                make_fixture(entry)
                code, output = run_verifier()
                self.assertEqual(code, 0, output)
                shutil.rmtree(STAGE)

    def test_missing_marker_fails(self):
        make_fixture()
        (STAGE / "Win7MergedDisc.tag").unlink()
        self.assertNotEqual(run_verifier()[0], 0)

    def test_missing_answer_fails(self):
        make_fixture()
        (STAGE / "Autounattend.xml").unlink()
        self.assertNotEqual(run_verifier()[0], 0)

    def test_missing_partition_script_fails(self):
        make_fixture()
        (STAGE / "PrepareFactoryDisk.cmd").unlink()
        self.assertNotEqual(run_verifier()[0], 0)

    def test_missing_aiK_launcher_fails(self):
        make_fixture()
        (STAGE / "AIK" / "StartCD.exe").unlink()
        self.assertNotEqual(run_verifier()[0], 0)

    def test_missing_essential_payload_fails(self):
        for filename in CORE:
            with self.subTest(filename=filename):
                make_fixture()
                (OEM / filename).unlink()
                self.assertNotEqual(run_verifier()[0], 0)
                shutil.rmtree(STAGE)

    def test_legacy_auto_driver_payload_rejected(self):
        for path in (STAGE / "TH67Drivers", OEM / "TH67FullDrivers.required",
                     OEM / "Install_TH67_Drivers.ps1"):
            with self.subTest(path=path):
                make_fixture()
                path.write_bytes(b"obsolete fixture")
                self.assertNotEqual(run_verifier()[0], 0)
                shutil.rmtree(STAGE)

    def test_missing_native_tool_fails(self):
        for name in ("findstr.exe", "fc.exe"):
            with self.subTest(name=name):
                make_fixture()
                (STAGE / "FactoryNative" / name).unlink()
                self.assertNotEqual(run_verifier()[0], 0)
                shutil.rmtree(STAGE)

    def test_empty_winpe_fails(self):
        make_fixture()
        (OEM / "CapturePE.wim").write_bytes(b"")
        self.assertNotEqual(run_verifier()[0], 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
