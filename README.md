# Windows 7 Professional SP1 x64 UEFI USB 自动部署与原生恢复

[中文完整教程](docs/USB_DEPLOYMENT_ZH.md) | [English](docs/USB_DEPLOYMENT_EN.md) | [历史 DVD 版说明](https://github.com/SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery/blob/f38eccbbebe6a4dc2d4da765efca99cddb76f667/README.md)

当前为 U 盘候选版本，旧版 DVD 说明已废弃。

制作主机：Windows 11 x64。目标机：Windows 7 Professional SP1 x64，UEFI/GPT。使用 64GB U 盘；不需要 DVD。审核模式全部驱动手动安装，不提供自动驱动功能。

**警告：部署自动清空内部 Disk 0。务必先外部整盘备份并确认只有目标内部硬盘及安装 U 盘。** 现有应答文件固定 Disk 0 Partition 3，所以必须确认内部盘为 Disk 0、安装 U 盘为 Disk 1；编号不同、额外磁盘或无法证实介质归属时停止，不能绕过检查。

## Win11 制作步骤
1. 安装简中 AIK 完整版 [KB3AIK_CN.iso](https://www.microsoft.com/zh-cn/download/details.aspx?id=5753) 及 [SP1 补充包 waik_supplement_zh-cn.iso](https://www.microsoft.com/zh-cn/download/details.aspx?id=5188)。使用 UltraISO 将完整原版 AIK 解压到 C:\Win7AIKSource，运行 StartCD.exe 或 wAIKAMD64.msi 安装。补充包单独解压到 C:\Win7AIKSupplement，以管理员 CMD 执行：
   xcopy "C:\Win7AIKSupplement\*" "C:\Program Files\Windows AIK\Tools\PETools\" /ERDY
   如 AIK 位于其他目录则相应调整。原版 AIK 文件仍会完整复制到 U 盘。
2. 下载完整仓库并解压到任意位置，双击 `current\Build\03_Rebuild_And_Verify_Win7_Deployment.cmd`。成功标志为 PASS: CLEAN REBUILD AND FILE VERIFICATION COMPLETE.；生成目录 C:\Win7UltraISO_Additions，日志 C:\Win7Rebuild_Logs。名称沿用历史版本，不代表需要光盘。
3. Windows SIM 分别验证 Autounattend.xml 和 OOBE_Unattend.xml；确认原版 install.wim 包含 Windows 7 PROFESSIONAL。
4. 用 [Rufus](https://rufus.ie/) 选择原版 Win7 SP1 x64 ISO、64GB U 盘、GPT/UEFI、FAT32（固件支持时）。Rufus 会清空所选 U 盘，务必选对。此版本只支持未分卷 install.wim，所有文件须小于 4 GiB；如果超限就停止，不要选择自动分卷或 NTFS/UEFI:NTFS 方案。64GB 容量足够不代表单文件无限制。
5. 将 C:\Win7UltraISO_Additions 内部所有文件和目录合并到 U 盘根目录，不覆盖原版 sources\install.wim、boot.wim 和 EFI 引导文件。确保 EFI\BOOT\BOOTX64.EFI 存在；若原版 Win7 ISO 缺失，从原版 x64 install.wim 提取 Windows\Boot\EFI\bootmgfw.efi，复制为该路径，保留原版 EFI BCD。
6. 核对根目录 Win7MergedDisc.tag、Autounattend.xml、PrepareFactoryDisk.cmd、AIK 和 sources\$OEM$\$1\FactoryAutomation。旧文件名保留，实际介质是 U 盘。

## 目标机
1. 仅连接一块待清空的内部硬盘及安装 U 盘；使用 TH67+ USB 2.0 接口，选择 UEFI USB（如有 Secure Boot 则关闭），不要选 Legacy。
2. 安装程序先核对 Disk 0 内部总线、Disk 1 USB 总线和 U 盘盘符归属，再自动清空 Disk 0、创建 EFI 100 MiB、MSR 128 MiB、Windows 及 32 GiB Recovery；自动安装到 Partition 3。若磁盘编号颠倒或判断不明，直接停止。
3. 第一次自动重启后应启动内部 Windows Boot Manager，**不再次启动 U 盘安装程序**；U 盘仍插着，直至审核模式初始化完成。确认 C:\FactoryAutomation\Logs\audit.ready 存在且 audit-console.txt 出现 READY。
4. 拔掉 U 盘，然后手动安装全部驱动，必要时重启继续审核模式。完成后双击桌面“驱动安装完成后继续.cmd”。脚本会确认只剩内部 Disk 0 才封装。
5. 预期自动完成 Sysprep、一次性 WinPE 3.1 启动、捕获及注册镜像、临时文件清理、隐藏恢复分区、OOBE。捕获前再次检查磁盘数量；期间不要重新插入 U 盘。
6. 完成 OOBE 后检查 reagentc /info，并真实测试无 U 盘的原生恢复功能。恢复后应保留驱动并进入 OOBE。

## 验收状态
本次 U 盘兼容性修订是候选版本，尚未真实 UEFI USB 启动、Win7 安装及恢复。Windows 7 的旧版 DiskPart/WMI USB 识别可能因固件或介质变化而停止；禁止绕过保护。原有 DVD 归档仅供历史参考。

## 验收和历史文件
[测试清单](docs/TEST_CHECKLIST.md) | [已知问题](docs/KNOWN_ISSUES.md) | [历史归档](docs/ARCHIVE_INDEX.md)。目标机的 Win7、WinPE 3.1 和真实 USB 安装恢复尚待实机验收。历史归档不作为当前部署入口。
