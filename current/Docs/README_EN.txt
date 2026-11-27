Windows 7 Professional SP1 x64 - UltraISO + AIK Single-DVD Deployment
=================================================================

STATUS: Static fixes applied. NOT validated end-to-end on Windows 7 UEFI hardware.
This is a destructive single-disk deployment; keep a complete offline disk backup.

Preparation:
1. Install Windows 7 AIK and extract its original disc directory to C:\Win7AIKSource. StartCD.exe may be at the root or in x64\StartCD.exe. Preserve its original directory structure; both layouts are accepted. Also verify installed AIK ImageX and copype tools.
2. Run Build\00_Prepare_Files_For_UltraISO.cmd, then Build\01_Verify_Staging_For_UltraISO.cmd.
3. Open the ORIGINAL UEFI-bootable Windows 7 Professional SP1 x64 ISO in UltraISO.
4. MERGE the contents of C:\Win7UltraISO_Additions into the original ISO. Keep its original EFI boot catalog, sources\install.wim, setup.exe and support files.
5. Verify root Win7MergedDisc.tag, Autounattend.xml, AIK real directory, and sources\$OEM$.
6. Use ImageX /info on the source install.wim to confirm the answer-file image name matches Windows 7 PROFESSIONAL.
7. Validate UEFI optical boot in a test VM. Check ISO capacity and burn with UltraISO to DVD DL.

Automated target flow (single internal Disk 0):
- UEFI boot automatically ERASES Disk 0 and builds ESP 100 MiB, MSR 128 MiB, Windows remainder.
- Automatically enter Audit Mode. Audit script preflights DVD, WinRE, PE and partition layout; shrinks Windows by 32 GiB and creates Recovery at the end.
- Manually install drivers. In Audit Mode run desktop 驱动安装完成后继续.cmd only once when finished.
- Sysprep /oobe /quit runs, then an isolated BCD WinPE one-time entry is created; machine reboots.
- WinPE uses ImageX to capture and verify a single-image OOBE WIM; Recovery GPT attributes are changed only after capture succeeds.
- Windows reboots to OOBE. Verify reagentc /info, F8 WinRE and a full restoration with an external backup available.

Safety:
- shrink.started prevents blindly shrinking twice after partial failure.
- sealed.flag prevents running Sysprep twice.
- Capture failures stop without reboot or formatting Windows.
- The factory WIM does not include EFI. Create an external whole-disk backup.
- Microsoft documents ImageX/WinPE 3.0 capture failures in some Windows 7 environments; no patched binary is bundled.
