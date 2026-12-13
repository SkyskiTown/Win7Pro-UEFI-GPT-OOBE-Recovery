# 测试检查清单（CI 与原生环境分开记录）

- [ ] 重新制作 UltraISO 合盘 ISO，确认启动映像和容量
- [ ] 在测试设备上 UEFI 从 DVD DL 成功启动 Win7 安装程序
- [ ] 检查 GPT、100 MiB ESP、128 MiB MSR、Windows 分区
- [ ] 检查所有分区的 `StartingOffset` 可以被 1048576 整除
- [ ] 安装结束自动进入 Audit Mode
- [ ] Win7 Setup 安装前已创建 EFI、MSR、Windows、末尾 32 GiB Recovery（四分区）
- [ ] 审核模式不调整分区，手动安装全部驱动
- [ ] WinRE/Recovery 准备步骤无报错
- [ ] 完成所有驱动安装后，运行桌面继续脚本
- [ ] Sysprep 返回 OOBE，专用 WinPE 完成离线捕获
- [ ] ImageX 单索引 WIM 含 Professional 版本标记，校验成功
- [ ] 脱机 REAgentC 成功登记最终镜像且两个位置均指向 Disk 0 partition 4，保存 reagentc-final-register.txt 和 reagentc-final-info.txt
- [ ] 两个专用捕获 BCD 对象及 FactoryTools 已清除，原生 WinRE 启动配置保留
- [ ] 日志已复制并逐个校验至 C:\FactoryAutomation\Logs\FinalCapture，恢复分区无临时捕获文件及识别标记
- [ ] 恢复分区隐藏且可从 WinRE 访问
- [ ] 拔出 DVD，OOBE 完成后 reagentc /info 仍指向隐藏分区
- [ ] 控制面板高级恢复方法及 F8 均显示原生重新安装 Windows，不提示插入安装 DVD
- [ ] 原生恢复后核对驱动与再次恢复能力，并记录是否生成 Windows.old
- [ ] 完整出厂恢复测试通过：从已创建用户的系统还原到驱动已安装的首次 OOBE
- [ ] 外部完整磁盘备份恢复测试通过

- [ ] 原版 Win7 Setup PE Panther UEFI/BIOS 日志检测（含缺失日志拒绝清盘）
- [ ] 零盘、多盘、非 Disk 0、未知总线均拒绝清盘
- [ ] 简中/英文 DiskPart 四分区与 MSR 类型验证
- [ ] WIM 内无 FactoryAutomation；原安装系统诊断日志仍可读取
- [ ] 原生 PS 2.0 / .NET 3.5.1 执行及 WSIM 验证

- [ ] Win7 reagentc /info 的 Windows RE enabled 与 Setup enabled 为 1；封装前验证
- [ ] PE 在 ImageX 捕获前读取脱机配置；最终注册后再次验证路径
- [ ] 原安装 Windows 分区的 CapturePE.wim/boot.sdi 临时副本已清除

- [x] 完整捕获 CMD 的临时文件模拟测试：成功流程、各阶段失败不错误重启；实际 Win7 命令及捕获仍待旧版环境验收。

- [x] GitHub Server 2022 上用真正的 PowerShell 2.0 执行只读检查：powershell.exe -Version 2 -NoProfile -ExecutionPolicy Bypass -File tests\test_ps2_compat.ps1。若 hosted runner 不具备 2.0，明确记为未执行；在 Win7 SP1 VM 补测。该检查不操作真实磁盘、BCD 或 Sysprep。

- [x] PowerShell 2.0 完整封装控制流（模拟系统命令、实际临时文件）：正常、前置检查、Sysprep、各 BCD 调用和重启错误。旧 BCD 项必须在 Sysprep 前拦截。

- [x] PowerShell 2.0 审核初始化完整模拟：DVD、分区映射、原生恢复注册、失败不得生成 audit.ready；实际 Win7/WinPE 工具仍待验证。

- [x] 完整清盘前置检查与分区 CMD 模拟（21 场景）：任何前置失败不调用清盘，带星号的磁盘行计数、总线过滤及失败不生成 ready。实际 WinPE 3.1 DiskPart 输出及分区仍待验证。

- [ ] 在实际 Windows 11 x64、已安装简中 AIK 及 SP1 补充包的制作主机运行 03；自动调用原生 AIK 测试，验证成功标志 WIN7_NATIVE_AIK_FIXTURE_COMPLETE 后才清理旧生成目录，无需单独执行测试。

CI 基线：be47f5e，[完整日志](https://github.com/SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery/actions/runs/49069911902)。已勾选的项目仅表示在 CI 隔离环境中通过；未勾选的项目必须使用真正的 Win7、AIK 或 WinPE 3.1 实测。不得因 CI 成功直接勾选原生验收项目。

## USB-only candidate additions
- [ ] Windows 11 FAT32 USB authoring and original EFI boot file verification.
- [ ] WinPE 3.1 physical disk enumeration and USB source volume binding (internal Disk 0, USB Disk 1).
- [ ] Audit WMI source ownership; remove USB after audit.ready; continuation/capture refuse extra disks.
- [ ] Full installation and actual native recovery with USB removed.
