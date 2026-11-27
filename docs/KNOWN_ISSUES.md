# 当前状态与已知待验证事项

**此仓库的首要目的是备份，不是声明部署已经可靠。** 最新原始包按字节原样保存于 `archive/deployment-packages/`，可编辑内容位于 `current/`。

## 需要解决或实测的问题

1. **缺少光盘标记文件**：`current/Payload/AuditInitialize.ps1` 通过 `Win7MergedDisc.tag` 检查 DVD；当前 `current/Build/00_Prepare_Files_For_UltraISO.cmd` 未看到创建这个标记文件的步骤。这会让审计准备阶段停在“未找到合并安装 DVD”。应在安全测试后补齐构建步骤。
2. **Windows 7 / UEFI 的一次性捕获启动项**：`ContinueAfterDrivers.ps1` 创建 BCD RAMDisk 启动项后调用 Sysprep `/oobe /reboot`。实际启动顺序、Sysprep 处理及 WinPE 3.0 的 UEFI 兼容性仍需测试。
3. **Windows 7 WinRE 注册语法与恢复 UI**：`reagentc /setosimage` 是否能被目标 Win7 Pro 的 F8 恢复界面正确调用，不能只看登记成功；必须执行完整的离线恢复验证。
4. **容量**：32 GiB 恢复分区是否足够保存初始系统镜像、捕获后的镜像以及临时文件，需要实测；首次复制原始 install.wim 和新生成 install.wim 时会短暂并存。
5. **分区收缩**：Windows 7 安装后能否在 Audit Mode 自动收缩 32 GiB，受实际磁盘容量、不可移动文件等因素影响。脚本在失败时应停止，不能强行清盘。
6. **UltraISO EFI 启动结构**：合并文件后的 ISO 必须保留原版 UEFI El Torito 启动映像；需要在 UEFI 虚拟机或备用设备中验证。
7. **自动恢复到 OOBE**：离线 ImageX 捕获不会自动证明 Windows 7 的内置重装菜单可完成重新分区、EFI 修复及 OOBE 恢复。整盘备份应另行保存。

## 首次测试原则

- 在无重要数据的备用磁盘或虚拟机上运行。
- 确认只有一个目标硬盘，Disk 0 的型号和容量无误。
- 安装、恢复、再次恢复分别测试，不以一次正常启动代替完整恢复测试。
- 测试前对 EFI、Windows、Recovery 作外部整盘备份。
