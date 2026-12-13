"""Non-destructive regression tests for the Windows 7 factory-deployment source.

These validate configuration relationships and safety sequencing. They DO NOT
invoke Windows Setup, DiskPart, Sysprep, ImageX or reagentc.
"""
from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
P = ROOT / "current" / "Payload"
B = ROOT / "current" / "Build"
NS = {"w": "urn:schemas-microsoft-com:unattend"}


def source(path):
    return path.read_text(encoding="utf-8-sig")


def exe_lines(path):
    return source(path).replace("\r\n", "\n").splitlines()


class Configuration(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.answer = ET.parse(P / "Autounattend.xml").getroot()
        cls.oobe = ET.parse(P / "OOBE_Unattend.xml").getroot()

    def test_answer_structure(self):
        self.assertEqual(self.answer.tag, "{urn:schemas-microsoft-com:unattend}unattend")
        passes = [p.get("pass") for p in self.answer.findall("w:settings", NS)]
        self.assertEqual(passes, ["windowsPE", "oobeSystem", "auditUser"])

    def test_wipes_only_declared_disk_zero(self):
        self.assertIsNone(self.answer.find(".//w:DiskConfiguration", NS))
        disk = source(P / "PrepareFactoryDisk.cmd")
        self.assertEqual(set(re.findall(r"echo select disk (\d+)", disk)), {"0"})
        self.assertIn("echo clean", disk)
        self.assertNotIn("clean all", disk)
        self.assertLess(disk.index("Detected boot environment: UEFI"), disk.index("echo clean"))
        self.assertLess(disk.index('if not "%DISKCOUNT%"=="1" goto FAIL'), disk.index("echo clean"))
        self.assertLess(disk.index('if not "%DISKNUMBER%"=="0" goto FAIL'), disk.index("echo clean"))

    def test_partition_layout_and_order(self):
        disk = source(P / "PrepareFactoryDisk.cmd")
        commands = ["echo convert gpt", "echo create partition efi size=100",
                    "echo create partition msr size=128", "echo create partition primary\n",
                    "echo format quick fs=ntfs label=Windows",
                    "echo shrink desired=32768 minimum=32768",
                    "echo create partition primary size=32768",
                    "echo format quick fs=ntfs label=FACTORYREC"]
        self.assertEqual(sorted(disk.index(c) for c in commands), [disk.index(c) for c in commands])
        self.assertNotIn("noerr", disk.lower().replace("do not use noerr", ""))
        self.assertIn("if errorlevel 1 goto FAIL", disk)
        self.assertIn("goto FAIL", disk[disk.index(":FAIL\n"):])

    def test_filesystem_and_os_target(self):
        self.assertIn("echo format quick fs=fat32 label=System", source(P / "PrepareFactoryDisk.cmd"))
        self.assertEqual(self.answer.findtext(".//w:InstallTo/w:DiskID", namespaces=NS), "0")
        self.assertEqual(self.answer.findtext(".//w:InstallTo/w:PartitionID", namespaces=NS), "3")

    def test_professional_selection_and_oobe(self):
        self.assertEqual(self.answer.findtext(".//w:MetaData/w:Value", namespaces=NS),
                         "Windows 7 PROFESSIONAL")
        self.assertEqual(self.answer.findtext(".//w:Reseal/w:Mode", namespaces=NS), "Audit")
        self.assertEqual(self.oobe.findtext(".//w:Reseal/w:Mode", namespaces=NS), "OOBE")

    def test_audit_entrypoint_and_file(self):
        command = self.answer.findtext("w:settings[@pass='auditUser']//w:RunSynchronousCommand/w:Path", namespaces=NS)
        pe_command = self.answer.findtext("w:settings[@pass='windowsPE']//w:RunSynchronousCommand/w:Path", namespaces=NS)
        self.assertIn("PrepareFactoryDisk.cmd", pe_command)
        self.assertLessEqual(len(pe_command), 259)
        self.assertEqual(command.lower(), r"cmd.exe /c c:\factoryautomation\auditstart.cmd")
        self.assertTrue((P / "AuditStart.cmd").is_file())


class BuildAndStaging(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.build = source(B / "00_Prepare_Files_For_UltraISO.cmd")
        cls.verify = source(B / "01_Verify_Staging_For_UltraISO.cmd")

    def test_only_ultraiso_for_authoring(self):
        self.assertIn("ULTRAISO", self.build)
        self.assertNotIn("oscdimg", self.build.lower())
        self.assertIn("MERGE sources FOLDER", self.build)

    def test_native_win7_console_tools_staged_and_injected(self):
        rebuild = source(B / "03_Rebuild_And_Verify_Win7_Deployment.cmd")
        disk = source(P / "PrepareFactoryDisk.cmd")
        cap = source(P / "FactoryCapture.cmd")
        self.assertIn("Export-Win7NativeTools $iso $toolsDir", rebuild)
        self.assertIn("Assert-Win7NativeExe $file", rebuild)
        self.assertIn("0x8664", rebuild)
        self.assertIn("'/ReadOnly','/CheckIntegrity'", rebuild)
        self.assertIn("WIN7_NATIVE_TOOLS", self.build)
        self.assertIn(r'%STAGE%\FactoryNative', self.build)
        self.assertIn(r'%PEWORK%\mount\Windows\System32', self.build)
        self.assertIn(r'%STAGE%\FactoryNative', self.verify)
        self.assertIn(r'%~dp0FactoryNative\findstr.exe', disk)
        self.assertLess(disk.index('WIN7_FACTORY_FINDSTR_PROBE'), disk.index('echo clean'))
        self.assertLess(cap.index('WIN7_FACTORY_TOOL_PROBE'), cap.index('echo select disk 0'))
        self.assertIn('Same-File $file.FullName (Join-Path $sys32 $rel)', rebuild)

    def test_aik_source_variants(self):
        for rel in ("StartCD.exe", r"x64\StartCD.exe", "wAIKAMD64.msi",
                    r"x64\wAIKAMD64.msi", r"amd64\wAIKAMD64.msi"):
            self.assertIn(rel.lower(), self.build.lower())
            self.assertIn(rel.lower(), self.verify.lower())
        self.assertIn("if not defined AIKENTRY goto ERROR_INPUT", self.build)
        self.assertIn("if not defined AIKENTRY goto FAIL", self.verify)

    def test_winpe_prerequisites(self):
        for token in ("copype.cmd", "imagex.exe", "winpe.wim",
                      "CapturePE.wim", r"ISO\boot\boot.sdi", "startnet.cmd",
                      "FactoryCapture.cmd"):
            self.assertIn(token.lower(), self.build.lower())
        self.assertIn("/mountrw", self.build)
        self.assertIn("/unmount /commit", self.build)

    def test_stages_all_audit_dependencies(self):
        for f in ("AuditStart.cmd", "AuditInitialize.ps1", "Continue_After_Drivers.cmd",
                  "ContinueAfterDrivers.ps1", "OOBE_Unattend.xml"):
            self.assertIn(f, self.build)
            self.assertTrue((P / f).exists())
        self.assertIn(r'sources\$OEM$\$1\FactoryAutomation', self.build)
        self.assertIn("Win7MergedDisc.tag", self.build)
        self.assertIn("Win7MergedDisc.tag", self.verify)
        self.assertIn("PrepareFactoryDisk.cmd", self.build)
        self.assertIn("PrepareFactoryDisk.cmd", self.verify)

    def test_checks_robocopy_errorlevel(self):
        self.assertIn("if errorlevel 8 goto ERROR_COPY", self.build)
        self.assertIn("if exist", self.build)
        self.assertIn("if not exist", self.verify)

    def test_staging_check_is_read_only(self):
        self.assertNotRegex(self.verify.lower(), r"\bdiskpart\b|\bformat\b|\bsysprep\b")
        self.assertNotIn("del /", self.verify.lower())


class AuditPhase(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.audit = source(P / "AuditInitialize.ps1")
        cls.start = source(P / "AuditStart.cmd")

    def test_desktop_continuation(self):
        self.assertIn("驱动安装完成后继续.cmd", self.audit)
        self.assertIn("Continue_After_Drivers.cmd", self.audit)
        self.assertIn("AuditInitialize.ps1", self.start)

    def test_disc_and_image_preflight_before_mapping(self):
        self.assertLess(self.audit.index("Win7MergedDisc.tag"), self.audit.index("'map-recovery'"))
        self.assertIn("sources\\install.wim", self.audit)
        self.assertIn("Get-WmiObject Win32_DiskDrive", self.audit)
        self.assertIn("Expected exactly one physical disk", self.audit)

    def test_audit_uses_precreated_recovery(self):
        for token in ("shrink desired=", "create partition primary", "format fs=", "shrink.started"):
            self.assertNotIn(token, self.audit)
        self.assertIn("assign letter=R", self.audit)
        self.assertIn("R: is occupied by another volume", self.audit)
        self.assertIn("GetRelated('Win32_LogicalDisk')", self.audit)
        self.assertIn("Partition 4 is not the pre-created 32 GiB Recovery partition.", self.audit)

    def test_idempotency_guard(self):
        self.assertIn("audit.ready", self.audit)
        self.assertIn("Audit preparation already completed.", self.audit)
        self.assertIn("FactoryDisk.started", source(P / "PrepareFactoryDisk.cmd"))

    def test_offset_and_partition_count(self):
        self.assertIn("1048576", self.audit)
        self.assertIn("Expected 4 pre-created GPT partitions", self.audit)
        self.assertIn("Assert-FactoryLayout", self.audit)
        self.assertNotIn("$parts.Count -ne 4", self.audit)
        self.assertIn("e3c9e316-0b5c-4db8-817d-f92df00215ae", self.audit)
        self.assertIn("C: is not Disk 0 partition 3.", self.audit)

    def test_recovery_materials(self):
        for material in ("CapturePE.wim", "boot.sdi", "Winre.wim", "install.wim"):
            self.assertIn(material.lower(), self.audit.lower())
        self.assertIn("reagentc.exe /setreimage", self.audit)
        self.assertIn("reagentc.exe /setosimage", self.audit)
        self.assertIn("reagentc.exe /enable", self.audit)
        self.assertIn("Native RE or OS image is not registered on partition 4", self.audit)
        self.assertIn("Assert-NativeRecoveryInfo $nativeInfo", self.audit)
        self.assertIn("Windows 7 native reinstall is not enabled", self.audit)

    def test_targeted_error_path(self):
        # OnRequest uses 1/2 for reboot requests; failures must not return those codes.
        self.assertIn('if not "%RC%"=="0" exit /b 3', self.start)
        self.assertIn('set "RC=%errorlevel%"', self.start)
        self.assertRegex(self.start, r'(?m)^exit /b 0$')
        self.assertNotIn('exit /b %RC%', self.start)
        self.assertIn("audit-console.txt", self.start)
        self.assertNotIn("format C:", self.start.lower())


class ContinueAndBoot(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cont = source(P / "ContinueAfterDrivers.ps1")
        cls.wrapper = source(P / "Continue_After_Drivers.cmd")

    def test_resume_wrapper_targets_script(self):
        self.assertIn("ContinueAfterDrivers.ps1", self.wrapper)
        self.assertIn("continue-console.txt", self.wrapper)
        self.assertIn("if not", self.wrapper)

    def test_preflight_before_sysprep(self):
        self.assertLess(self.cont.index("audit.ready"), self.cont.index("Sysprep.exe"))
        self.assertIn("reboot pending", self.cont.lower())
        self.assertIn("R:\\FACTORYREC.marker", self.cont)
        self.assertIn("winload\\.efi", self.cont)

    def test_duplicate_sealing_blocked(self):
        self.assertIn("sealed.flag", self.cont)
        self.assertIn("Sysprep /quit", self.cont)
        self.assertNotIn("/generalize", self.cont.lower().replace("does not generalize", ""))

    def test_private_ramdisk_option(self):
        self.assertIn("Factory Capture RAMDisk Options", self.cont)
        self.assertIn("'/device'", self.cont)
        self.assertNotIn("'/set','{ramdiskoptions}'", self.cont)
        self.assertIn("ramdisksdidevice", self.cont)

    def test_sysprep_before_bcd_and_bootsequence(self):
        self.assertLess(self.cont.index("Start-Process -FilePath 'C:\\Windows\\System32\\Sysprep"),
                        self.cont.index("BCD @('/create'"))
        self.assertLess(self.cont.index("BCD @('/bootsequence'"),
                        self.cont.index("shutdown.exe /r /t 0"))
        self.assertIn("winload.efi", self.cont)
        self.assertIn("CapturePE.wim", self.cont)
        self.assertIn("reagentc-before-seal.txt", self.cont)
        self.assertLess(self.cont.index("reagentc-before-seal.txt"), self.cont.index("Start-Process -FilePath"))


class CapturePhase(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cap = source(P / "FactoryCapture.cmd")
        cls.start = source(P / "startnet.cmd")

    def test_pe_startup(self):
        self.assertLess(self.start.lower().index("wpeinit"),
                        self.start.lower().index("factorycapture.cmd"))

    def test_drive_mapping_and_markers(self):
        for token in ("select disk 0", "select partition 3", "select partition 4",
                      "assign letter=W", "assign letter=R", "FACTORYREC.marker"):
            self.assertIn(token, self.cap)

    def test_image_capture_and_verify(self):
        self.assertIn("imagex.exe /capture", self.cap.lower())
        self.assertIn("/compress maximum /verify", self.cap.lower())
        self.assertIn("imagex.exe /info", self.cap.lower())
        self.assertIn("install.new.wim", self.cap)
        self.assertLess(self.cap.index("/info R:\\RecoveryImage\\install.new.wim"),
                        self.cap.index("move R:\\RecoveryImage\\install.wim"))

    def test_native_final_registration(self):
        self.assertIn('/flags "Professional"', self.cap)
        self.assertIn("/verify /check", self.cap)
        self.assertLess(self.cap.index("reagentc-before-capture.txt"), self.cap.index("imagex.exe /capture"))
        self.assertIn("call :CHECKNATIVE", self.cap)
        self.assertIn(r"echo \FactoryAutomation", self.cap)
        self.assertIn(r"/config X:\FactoryCapture.ini", self.cap)
        register = r"reagentc.exe /setosimage /path R:\RecoveryImage /target W:\Windows"
        info = r"reagentc.exe /info /target W:\Windows > R:\Logs\reagentc-final-info.txt"
        self.assertLess(self.cap.index(r"move R:\RecoveryImage\install.new.wim R:\RecoveryImage\install.wim"), self.cap.index(register))
        self.assertLess(self.cap.index(register), self.cap.index(info))
        self.assertLess(self.cap.index(info), self.cap.index("factory-capture-success.txt"))
        self.assertIn("if errorlevel 1 goto FAIL", self.cap[self.cap.index(register):self.cap.index("factory-capture-success.txt")])
        self.assertNotIn("/index 1", self.cap)
        self.assertLess(self.cap.index("echo remove letter=R"), self.cap.index("echo set id=de94"))

    def test_temporary_capture_cleanup(self):
        self.assertIn(r'S:\EFI\Microsoft\Boot\BCD', self.cap)
        self.assertIn("{eb190ba4-56db-439c-99e8-25a904b932e6}", self.cap)
        self.assertIn("{b2646418-46d1-44f6-9792-151a6427f211}", self.cap)
        verify = self.cap.index("reagentc-final-info.txt")
        delete_loader = self.cap.index('/delete %CAPTUREID% /cleanup')
        delete_ram = self.cap.index('/delete %CAPTURERAM% /cleanup')
        delete_files = self.cap.index(r"del /f /q R:\FactoryTools\CapturePE.wim")
        hide = self.cap.index("echo set id=de94")
        self.assertLess(verify, delete_loader)
        self.assertLess(delete_loader, delete_ram)
        self.assertLess(delete_ram, delete_files)
        self.assertLess(delete_files, hide)
        self.assertIn(r"fc /b R:\Logs\%%F W:\FactoryAutomation\Logs\FinalCapture\%%F", self.cap)
        self.assertNotIn("/delete {ramdiskoptions}", self.cap.lower())
        self.assertNotRegex(self.cap.lower(), r"(?m)^\s*(del|rd)\s+.*r:\\recovery(?:\\|\s|$)")
        self.assertIn("echo remove letter=S", self.cap)
        self.assertIn(r"if exist R:\FactoryTools\ goto FAIL", self.cap)

    def test_capture_before_hide(self):
        self.assertLess(self.cap.index("factory-capture-success.txt"),
                        self.cap.index("set id=de94bba4-06d1-4d40-a16a-bfd50179d6ac"))
        self.assertIn("gpt attributes=0x8000000000000001", self.cap)

    def test_no_destructive_restore_during_capture(self):
        self.assertNotRegex(self.cap.lower(), r"\bformat\s+w:")
        self.assertNotRegex(self.cap.lower(), r"\bclean\s+all\b")
        self.assertNotIn("imagex.exe /apply", self.cap.lower())

    def test_fail_path_exists(self):
        self.assertIn("goto FAIL", self.cap)
        self.assertIn(":FAIL", self.cap)
        self.assertIn("cmd.exe", self.cap)
        self.assertIn("X:\\HideFactory.log", self.cap)


class Documentation(unittest.TestCase):
    def test_readme_is_chinese_and_has_safety_warning(self):
        readme = source(ROOT / "README.md")
        self.assertIn("中文", readme)
        self.assertIn("Disk 0", readme)
        self.assertIn("PrepareFactoryDisk.cmd", readme)
        self.assertIn("UltraISO", readme)
        self.assertIn("实机", readme)

    def test_historical_sources_preserved(self):
        archives = list((ROOT / "archive" / "deployment-packages").glob("*.zip"))
        self.assertGreaterEqual(len(archives), 9)
        self.assertTrue((ROOT / "SHA256SUMS.txt").is_file())


class SingleBuildEntry(unittest.TestCase):
    def test_split_wim_export_and_staging(self):
        build = source(B / "03_Rebuild_And_Verify_Win7_Deployment.cmd")
        for token in ("Get-SplitWimParts", "Convert-SplitInstallWim", "'/ref',$pattern,'/check','/export'", "Incomplete SWM set", "imagex-exported-win7", "Temporary merged WIM removed", "Unexpected replacement installation image"):
            self.assertIn(token, build)
        self.assertIn(r"sources\install.wim", build)
        self.assertLess(build.index("Convert-SplitInstallWim $original $normalized"), build.index("'/Mount-Wim'"))
        self.assertLess(build.index("Export-Win7NativeTools $iso $toolsDir"), build.index("Remove-Item -LiteralPath $target"))

    def test_professional_metadata_uses_numeric_index(self):
        build = source(B / "03_Rebuild_And_Verify_Win7_Deployment.cmd")
        self.assertNotIn("/Name:Windows 7 PROFESSIONAL", build)
        self.assertIn("function Get-ProfessionalWimIndex", build)
        self.assertIn("Get-ProfessionalWimIndex $original ([bool]$normalized)", build)
        self.assertIn("('/Index:'+$index)", build)
        self.assertIn("Expected exactly one Windows 7 PROFESSIONAL SP1 x64 Client image by metadata", build)
        helper = build.split("function Get-ProfessionalWimIndex(", 1)[1].split("function Export-Win7NativeTools(", 1)[0]
        self.assertNotIn("Name[", helper)
        self.assertIn("ServicePack Level", helper)
        self.assertIn("Installation[", helper)
        self.assertIn("DISM returned an unexpected Professional image index", build)
        self.assertIn("!$sourceMountAttempted -and (Test-Path -LiteralPath $normalized", build)

    def test_split_wim_media_preserved_and_audit_export(self):
        audit = source(P / "AuditInitialize.ps1")
        disk = source(P / "PrepareFactoryDisk.cmd")
        build = source(B / "00_Prepare_Files_For_UltraISO.cmd")
        self.assertIn(r"sources\install.swm", disk)
        self.assertIn(r"sources\install2.swm", disk)
        self.assertLess(audit.index("Get-SplitWimParts $src"), audit.index("'map-recovery'"))
        self.assertIn("Export-AuditSplitWim $src $pending", audit)
        self.assertIn("/ref $pattern /check /export", audit)
        self.assertLess(audit.index("Export-AuditSplitWim $src $pending"), audit.index("reagentc.exe /setosimage"))
        self.assertIn(r'%OEM%\imagex.exe', build)

    def test_iso_volume_resolution_and_failure_log(self):
        build = source(B / "03_Rebuild_And_Verify_Win7_Deployment.cmd")
        self.assertIn("[string]$volume.DriveLetter", build)
        self.assertIn(r"('{0}:\sources\install.wim' -f $letter)", build)
        self.assertIn("Get-DiskImage -ImagePath $iso -ErrorAction Stop", build)
        self.assertIn("Resolve-IsoWim $iso", build)
        self.assertIn("iso-volume.txt", build)
        self.assertIn("failure.txt", build)
        self.assertNotIn("$_.DriveLetter+':", build)

    def test_resolves_repository_and_runs_native_check_before_cleanup(self):
        build = source(B / "03_Rebuild_And_Verify_Win7_Deployment.cmd")
        self.assertIn("Split-Path -Parent (Split-Path -Parent $env:REBUILD_SELF)", build)
        self.assertIn("Assert-PreparationHost (Get-WmiObject Win32_OperatingSystem) ([IntPtr]::Size)", build)
        self.assertLess(build.index("Assert-PreparationHost (Get-WmiObject"), build.index("Invoke-Native $prep"))
        self.assertNotIn(r"C:\Win7Deployment\current", build)
        self.assertIn(r"tests\test_native_aik.ps1", build)
        self.assertNotIn("'-Version','2'", build)
        self.assertIn("'-NoProfile','-ExecutionPolicy','Bypass','-File',$nativeCheck", build)
        self.assertIn("requires Windows 11 x64", build)
        self.assertIn("Windows 7 SP1 x64", source(P / "AuditInitialize.ps1"))
        self.assertLess(build.index("WIN7_NATIVE_AIK_FIXTURE_COMPLETE"), build.index("Remove-Item -LiteralPath $target"))
        self.assertLess(build.index("WIN7_NATIVE_AIK_FIXTURE_COMPLETE"), build.index("Invoke-Native $prep"))
        native = source(ROOT / "tests" / "test_native_aik.ps1")
        self.assertIn("$_.Trim()", native)
        self.assertIn("WIN7_NATIVE_AIK_FIXTURE_COMPLETE", native)


class ManualDriversOnly(unittest.TestCase):
    def test_no_auto_driver_entry_or_installer(self):
        self.assertFalse((B / "04_Build_TH67_Full_Drivers.cmd").exists())
        self.assertFalse((P / "Install_TH67_Drivers.ps1").exists())
        self.assertFalse((ROOT / "current" / "Drivers" / "TH67").exists())
        for path in (B / "00_Prepare_Files_For_UltraISO.cmd",
                     B / "03_Rebuild_And_Verify_Win7_Deployment.cmd",
                     P / "AuditStart.cmd", P / "ContinueAfterDrivers.ps1"):
            body = source(path)
            for token in ("TH67_FULL_DRIVERS", "TH67FullDrivers.required",
                          "Install_TH67_Drivers.ps1", "all-drivers.done"):
                self.assertNotIn(token, body)
        self.assertEqual(ET.parse(P / "Autounattend.xml").getroot().findtext("w:settings[@pass='auditUser']//w:RunSynchronousCommand/w:WillReboot", namespaces=NS), "OnRequest")

    def test_aik_is_zh_cn(self):
        for name in ("README_ZH.txt", "README_EN.txt"):
            readme = source(ROOT / "current" / "Docs" / name)
            self.assertIn("KB3AIK_CN.iso", readme)
            self.assertIn("waik_supplement_zh-cn.iso", readme)
            self.assertNotIn("microsoft.com/en-us/download/details.aspx?id=5753", readme)


if __name__ == "__main__":
    unittest.main(verbosity=2)
