# Windows 7 Professional SP1 x64 UEFI USB deployment

**Current workflow: 64 GB USB, not optical disc.** Windows 11 x64 preparation host; Windows 7 Professional SP1 x64 target; original Simplified Chinese Windows 7 AIK + SP1 supplement; manual driver installation in Audit Mode. No automatic driver installer.

**WARNING: the deployment erases the entire internal Disk 0.** Back up externally first. Only the target internal disk and the installation USB may be connected. Setup requires internal Disk 0 and USB Disk 1; if their order differs, or USB ownership cannot be proved, it stops before clean. Do not bypass this protection.

## Windows 11 preparation
1. Install original zh-CN AIK (KB3AIK_CN.iso) and apply zh-CN SP1 supplement (waik_supplement_zh-cn.iso). Extract original AIK media to C:\Win7AIKSource and install using StartCD.exe or wAIKAMD64.msi. Extract supplement separately to C:\Win7AIKSupplement and run elevated CMD:
   xcopy "C:\Win7AIKSupplement\*" "C:\Program Files\Windows AIK\Tools\PETools\" /ERDY
   Adjust the destination if AIK was installed elsewhere.
2. Extract current repository anywhere, run current\Build\03_Rebuild_And_Verify_Win7_Deployment.cmd. Require PASS: CLEAN REBUILD AND FILE VERIFICATION COMPLETE. Logs: C:\Win7Rebuild_Logs.
3. Validate both answer files against the original Professional SP1 x64 catalog in Windows SIM. Verify original install.wim contains Windows 7 PROFESSIONAL.
4. Use Rufus (https://rufus.ie/) to create a UEFI (non-CSM boot selection) Windows 7 x64 installation USB using the original ISO; choose FAT32 and GPT where supported by firmware. Rufus erases the selected USB, so verify it is the 64 GB USB. Do not use NTFS-only, Ventoy, split WIM or multi-volume media for this version. All files must be smaller than 4 GiB. If install.wim is larger, stop: split-WIM support is not implemented.
5. Merge CONTENTS of C:\Win7UltraISO_Additions into the USB root, preserving original sources\install.wim, boot.wim and EFI boot files. Ensure EFI\BOOT\BOOTX64.EFI exists. If original Windows 7 media lacks it, extract Windows\Boot\EFI\bootmgfw.efi from the original x64 install.wim and copy it as EFI\BOOT\BOOTX64.EFI, retaining original EFI boot BCD files. The old staging and marker names are retained for compatibility; no DVD is needed.
6. Before booting, verify root Autounattend.xml, PrepareFactoryDisk.cmd, Win7MergedDisc.tag, AIK, sources\install.wim and sources\$OEM$\$1\FactoryAutomation. Disable Secure Boot if available; select UEFI USB, not legacy BIOS. Windows 7 normally needs USB 2.0 on TH67+ unless native USB drivers are available.

## Target deployment
1. Connect one internal target disk and this USB only. Select UEFI USB in firmware boot menu. Setup checks disk list, internal bus of Disk 0, USB bus of Disk 1 and the source drive letter on Disk 1 before issuing clean on Disk 0. Disk 0 partition 3 is the fixed unattended install destination. Any other enumeration stops; no automatic fallback or destructive guessing.
2. Setup creates ESP 100 MiB, MSR 128 MiB, Windows and 32 GiB Recovery, then installs Windows. Keep USB plugged in through initial Audit Mode; after first reboot boot internal Windows Boot Manager, not USB Setup again.
3. Audit checks the marked media is linked to USB Disk 1 by WMI; copies the original WIM and recovery payload. Wait for C:\FactoryAutomation\Logs\audit.ready and READY in audit-console.txt.
4. Remove the USB only after audit.ready, then install all drivers manually, restarting as needed. When done double-click the desktop continuation batch. It refuses to seal unless only internal Disk 0 is connected.
5. Sysprep OOBE, one-time WinPE capture, native REAgentC registration, cleanup, hiding and OOBE remain automatic. The capture PE checks the single Disk 0 before assigning letters. Do not reconnect USB until capture finishes.
6. Test reagentc /info, F8 and actual native recovery without USB. External backup remains required.

USB support is a new candidate, not hardware-verified. WinPE 3.1 may enumerate USB differently on different firmware; the guards deliberately stop rather than select another disk. Original WIM must be unsplit and fit FAT32. Prior DVD archives are historical only.
