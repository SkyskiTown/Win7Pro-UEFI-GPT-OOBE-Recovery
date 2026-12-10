Windows 7 Professional SP1 x64 - UltraISO + AIK Single-DVD Deployment
=================================================================

STATUS: Static fixes applied. NOT validated end-to-end on Windows 7 UEFI hardware.
This is a destructive single-disk deployment; keep a complete offline disk backup.

Preparation:
1. On a Windows 7 SP1 x64 preparation PC, download BOTH Microsoft ISO files in Simplified Chinese (zh-CN), NOT English:
   Windows 7 AIK full kit (KB3AIK_CN.iso): https://www.microsoft.com/zh-cn/download/details.aspx?id=5753
   Windows 7 SP1 AIK supplement (waik_supplement_zh-cn.iso): https://www.microsoft.com/zh-cn/download/details.aspx?id=5188
   Extract the complete original AIK disc to C:\Win7AIKSource and install it using StartCD.exe (root or x64) or the original wAIKAMD64.msi (root, x64 or amd64). Preserve the source directory and default installation path C:\Program Files\Windows AIK. Verify installed ImageX and copype tools.
   Extract the entire SP1 supplement to C:\Win7AIKSupplement separately. In an elevated CMD, run:
   xcopy "C:\Win7AIKSupplement\*" "C:\Program Files\Windows AIK\Tools\PETools\" /ERDY
   Adjust the target if AIK is installed elsewhere. After a successful copy, check the base image:
   dism /Get-WimInfo /WimFile:"C:\Program Files\Windows AIK\Tools\PETools\amd64\winpe.wim" /Index:1
   Require version 6.1.7601 (WinPE 3.1); stop if 6.1.7600 or an error appears. The supplement updates the prep PC only; the merged DVD AIK directory still contains the full original AIK disc files. WinPE 3.1 is a project requirement, not a universal Microsoft requirement.
2. Run Build\00_Prepare_Files_For_UltraISO.cmd as administrator, then Build\01_Verify_Staging_For_UltraISO.cmd. In an elevated CMD, verify the final capture image:
   dism /Get-WimInfo /WimFile:"C:\Win7UltraISO_Additions\sources\$OEM$\$1\FactoryAutomation\CapturePE.wim" /Index:1
   Require version 6.1.7601 before proceeding. The legacy build message may still say WinPE 3.0; DISM reports the actual image version. WinPE 3.1 capture and recovery have not been validated end-to-end.
3. Open the ORIGINAL UEFI-bootable Windows 7 Professional SP1 x64 ISO in UltraISO.
4. MERGE the contents of C:\Win7UltraISO_Additions into the original ISO. Keep its original EFI boot catalog, sources\install.wim, setup.exe and support files.
5. Verify root Win7MergedDisc.tag, Autounattend.xml, AIK real directory, and sources\$OEM$.
6. Use ImageX /info on the source install.wim to confirm the answer-file image name matches Windows 7 PROFESSIONAL.
7. Validate UEFI optical boot in a test VM. Check ISO capacity and burn with UltraISO to DVD DL.

Automated target flow (single internal Disk 0):
- UEFI boot automatically ERASES Disk 0 and builds ESP 100 MiB, MSR 128 MiB, Windows remainder.
- Automatically enter Audit Mode. Audit script preflights DVD, WinRE, PE and partition layout; shrinks Windows by 32 GiB and creates Recovery at the end.
- Generic build: manually install drivers. TH67+ PCB Ver. 6.1 profile: use Build\04_Build_TH67_Full_Drivers.cmd after reviewing all original driver packages and the manifest (see current/Drivers/TH67/README.md); Audit Mode automatically installs applicable packages and resumes after Setup-managed reboots. Physical verification is still required. In Audit Mode run desktop 驱动安装完成后继续.cmd only once when finished.
- Sysprep /oobe /quit runs, then an isolated BCD WinPE one-time entry is created; machine reboots.
- WinPE uses ImageX to capture and verify a single-image OOBE WIM; Recovery GPT attributes are changed only after capture succeeds.
- Windows reboots to OOBE. Verify reagentc /info, F8 WinRE and a full restoration with an external backup available.

Safety:
- shrink.started prevents blindly shrinking twice after partial failure.
- sealed.flag prevents running Sysprep twice.
- Capture failures stop without reboot or formatting Windows.
- The factory WIM does not include EFI. Create an external whole-disk backup.
- Microsoft documents ImageX/WinPE 3.0 capture failures in some Windows 7 environments; the PE supplement does not establish that ImageX is patched, and no patched binary is bundled.
