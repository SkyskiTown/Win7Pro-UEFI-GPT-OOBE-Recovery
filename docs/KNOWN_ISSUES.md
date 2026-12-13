# 修订状态与实机验证事项

## 已修复（代码检查）
- 构建目录补充 `Win7MergedDisc.tag`，与审计模式中的光盘检测对应。
- 2026-12-13 修订：安装阶段创建四个分区；审核阶段只映射 Recovery，检查光盘、WinRE 和盘符。
- 新版 windowsPE 分区脚本、UEFI 检测和失败中止须在 Win7 SP1 Setup 实机验证；不再使用旧审核收缩逻辑。
- 增加 `sealed.flag`，防止重复 Sysprep。
- 调整为 Sysprep `/oobe /quit` 完成后，再写入一次性 BCD 启动项并显式重启。
- 捕获 BCD RAMDisk 使用独立设备选项，不覆盖 WinRE 共用的 `{ramdiskoptions}`。
- ImageX 捕获并验证成功后才替换 install.wim；Recovery 隐藏前写入状态，隐藏后的验证日志写到 X:。
- 新增 UltraISO 准备目录校验脚本和静态检查。

## 仍需在 Windows 7 UEFI 实机验证（不可宣称已修复）
1. 合并 ISO 的 UEFI El Torito 光驱启动项、安装映像版本匹配及实际 DVD DL 容量。
2. Windows 7 AIK 的 WinPE 3.0/BCD 自定义设备选项是否可在 TH67+ 上一次性启动。
3. 审计模式里 Windows 7 的 WinRE 实际所在位置、`reagentc /setosimage` 与 `/setreimage` 的恢复菜单效果。
4. 32 GiB Recovery 是否够用；ImageX 3.0 的已知捕获故障是否触发。
5. 驱动安装重启后审计流程是否继续，以及 Sysprep /quit 后是否能如期进入 OOBE。
6. F8「修复计算机」是否可以完整从隐藏 Recovery 还原到安装完驱动的 OOBE 状态；EFI 分区损坏时的外部恢复。
7. 系统运行后是否有驱动、时钟或启动项兼容问题。

**未通过实机全流程之前，不应直接在唯一存放重要数据的硬盘使用。** 保留原版部署包于 archive/deployment-packages 供回滚。

## USB candidate
Only unsplit install.wim below FAT32 file size limit; UEFI USB + internal Disk 0 / USB Disk 1 required. USB detection in genuine WinPE 3.1 and Windows 7 WMI has not yet been hardware-verified. Old DVD documentation and archives are historical. Never bypass disk identity guards.
