Windows 7 Professional SP1 x64 - UltraISO + AIK Single-DVD Deployment
=================================================================

STATUS: Static fixes applied. NOT validated end-to-end on Windows 7 UEFI hardware.
This is a destructive single-disk deployment; keep a complete offline disk backup.

Preparation (Windows 11 x64 host, Windows 7 Professional SP1 x64 deployment target):
1. On a Windows 11 x64 preparation PC, download BOTH Microsoft ISO files in Simplified Chinese (zh-CN), NOT English:
   Windows 7 AIK full kit (KB3AIK_CN.iso): https://www.microsoft.com/zh-cn/download/details.aspx?id=5753
   Windows 7 SP1 AIK supplement (waik_supplement_zh-cn.iso): https://www.microsoft.com/zh-cn/download/details.aspx?id=5188
   Extract the complete original AIK disc to C:\Win7AIKSource and install it using StartCD.exe (root or x64) or the original wAIKAMD64.msi (root, x64 or amd64). Preserve the source directory and default installation path C:\Program Files\Windows AIK. Verify installed ImageX and copype tools.
   Extract the entire SP1 supplement to C:\Win7AIKSupplement separately. In an elevated CMD, run:
   xcopy "C:\Win7AIKSupplement\*" "C:\Program Files\Windows AIK\Tools\PETools\" /ERDY
   Adjust the target if AIK is installed elsewhere. After a successful copy, check the base image:
   dism /Get-WimInfo /WimFile:"C:\Program Files\Windows AIK\Tools\PETools\amd64\winpe.wim" /Index:1
   Require version 6.1.7601 (WinPE 3.1); stop if 6.1.7600 or an error appears. The supplement updates the prep PC only; the merged DVD AIK directory still contains the full original AIK disc files. WinPE 3.1 is a project requirement, not a universal Microsoft requirement.
2. Extract the complete repository anywhere without changing its structure. Double-click current\Build\03_Rebuild_And_Verify_Win7_Deployment.cmd and allow elevation. It automatically checks native AIK before cleanup, invokes 00 and 01, and verifies generated files. Install all drivers manually in Audit Mode. Require PASS: CLEAN REBUILD AND FILE VERIFICATION COMPLETE. Validate both answer files in original Windows SIM before merging.
3. Open the ORIGINAL UEFI-bootable Windows 7 Professional SP1 x64 ISO in UltraISO.
4. MERGE the contents of C:\Win7UltraISO_Additions into the original ISO. Keep its original EFI boot catalog, sources\install.wim, setup.exe and support files.
5. Verify root Win7MergedDisc.tag, Autounattend.xml, AIK real directory, and sources\$OEM$.
6. Use ImageX /info on the source install.wim to confirm the answer-file image name matches Windows 7 PROFESSIONAL.
7. Validate UEFI optical boot in a test VM. Check ISO capacity and burn with UltraISO to DVD DL.

Automated target flow (single internal Disk 0):
- UEFI boot automatically ERASES Disk 0 and builds ESP 100 MiB, MSR 128 MiB, Windows remainder, and a final 32 GiB Recovery partition.
- Automatically enter Audit Mode. Audit script preflights DVD, WinRE, PE and the four pre-created partitions; maps Recovery without resizing or creating partitions.
- Manually install all drivers in Audit Mode. Run desktop 驱动安装完成后继续.cmd only once when finished.
- Sysprep /oobe /quit runs, then an isolated BCD WinPE one-time entry is created; machine reboots.
- WinPE uses ImageX to capture and verify a single-image OOBE WIM; Recovery GPT attributes are changed only after capture succeeds.
- Windows reboots to OOBE. Verify reagentc /info, F8 WinRE and a full restoration with an external backup available.

Safety:
- PrepareFactoryDisk.cmd runs in windowsPE before OS installation, erases Disk 0 and creates EFI, MSR, Windows and final 32 GiB Recovery. Inspect X:\FactoryDisk.log on failure; do not blindly restart the wipe.
- sealed.flag prevents running Sysprep twice.
- Capture failures stop without reboot or formatting Windows.
- The factory WIM does not include EFI. Create an external whole-disk backup.
- Microsoft documents ImageX/WinPE 3.0 capture failures in some Windows 7 environments; the PE supplement does not establish that ImageX is patched, and no patched binary is bundled.

Native Windows 7 recovery: the Advanced recovery methods / F8 Repair Your Computer reinstall option must use the hidden partition's custom install.wim, without DVD. The PE registers the final WIM with Windows 7 REAgentC /setosimage /path R:\RecoveryImage /target W:\Windows and checks the reported locations before hiding. Native reinstall may leave Windows.old; actual offline registration and recovery remain untested on Windows 7.

After final image registration passes, remove only the two private capture BCD objects from the explicit EFI BCD store, delete temporary FactoryTools and marker, verify and transfer logs to C:\FactoryAutomation\Logs\FinalCapture, then hide Recovery. Native WinRE and install.wim remain. Cleanup failures stop automatic reboot. Hardware validation is still required.

Windows 7 compatibility: Setup Panther firmware evidence and a read-only single-disk preflight precede clean. DiskPart validates four GPT partitions rather than relying on WMI to expose the MSR. ImageX excludes FactoryAutomation. English/Simplified Chinese DiskPart output only. Actual Windows 7/WinPE 3.1 execution remains unverified.

Native Win7 PE tools: 03 now prompts for the path to the exact Windows 7 Professional SP1 x64 ISO used for the disc. It extracts findstr.exe, fc.exe and available language resources from the read-only Win7 WIM, embeds them in CapturePE.wim, and stages FactoryNative at the disc root. Merge this entire directory; never use Windows 11 versions. Runtime probes fail closed if these executables cannot run in PE.

SWM source: 03 detects the first install.swm (or install1.swm), validates all part headers, exports Professional to a standalone WIM with Windows 11 DISM, and checks it with original AIK ImageX. If staging contains sources\install.wim, remove ONLY old sources\install*.swm from the edited disc in UltraISO before merging all staged files. Preserve boot.wim, the original ISO and UEFI boot entries. Verify DVD DL capacity. Ordinary WIM sources require no replacement.
