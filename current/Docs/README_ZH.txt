Windows 7 Professional SP1 x64 | UltraISO + AIK 同盘自动审计部署
========================================================

使用范围：单硬盘、UEFI/GPT、Windows 7 专业版 SP1 x64。
版本状态：修复多处静态可确认的错误；未经 Windows 7 + TH67+ 实机端到端验证。正式覆盖重要数据之前必须先作外部整盘备份并验证恢复。

一、组件分工
Windows 7 提供 WinRE（Winre.wim）。Windows AIK 提供 WinPE 3.0、ImageX 等部署工具。
使用 UltraISO 打开原版 Windows 7 ISO，手动合并准备好的文件目录，不使用 oscdimg 生成 ISO，也不在 DVD 中嵌套 AIK.iso。
光盘根目录保留 Windows 7 原始文件、Autounattend.xml、Win7MergedDisc.tag；AIK 原版文件位于 AIK 目录，额外恢复脚本位于 sources\$OEM$ 中。

二、制作电脑
1. 安装 Windows 7 AIK，把原版 AIK 光盘真实文件全部解压到 C:\Win7AIKSource。StartCD.exe 只是安装入口：如果位于 x64 子目录可保留原位置；如果没有 StartCD.exe，可通过原版 AIK 内的 wAIKAMD64.msi（根目录、x64 或 amd64）安装。制作脚本已兼容这些目录，并完整保留 AIK 原有文件。安装完后仍要检查 ImageX 和 copype.cmd。
2. 以管理员身份运行 Build\00_Prepare_Files_For_UltraISO.cmd，输出目录为 C:\Win7UltraISO_Additions。
3. 执行 Build\01_Verify_Staging_For_UltraISO.cmd，确认准备目录包含必要文件。
4. 用 UltraISO 打开原版 UEFI 可启动的 Windows 7 Professional SP1 x64 ISO。
5. 将 C:\Win7UltraISO_Additions 内的所有目录和文件合并到打开的 ISO 根目录（sources 子目录必须合并，不能替换）。
6. 核对根目录有 Win7MergedDisc.tag、Autounattend.xml、AIK；核对原版 sources\install.wim 未被覆盖。
7. 用 AIK 的 ImageX /info 核对 Windows 7 安装映像内部名称匹配应答文件的 Windows 7 PROFESSIONAL。
8. 检查 UEFI El Torito 光盘启动项仍存在，并在 UEFI 虚拟机测试启动。另存为新 ISO，由 UltraISO 刻录 DVD DL。
9. ISO 总容量必须小于实际 DVD DL 可刻录容量。只看文件夹名字不足以确认完整。

三、目标电脑的自动流程
1. 仅连接一块目标硬盘与 DVD 光驱，以 UEFI 方式启动光盘；安装应答文件自动清空磁盘 0。
2. Windows Setup 建立 ESP 100 MiB、MSR 128 MiB、Windows 余下空间（Windows 7 默认 1 MiB 对齐）。
3. 安装完成自动进入 Audit Mode。脚本检查光盘、磁盘、WinRE、WinPE 后收缩系统分区 32 GiB，并在末尾创建 Recovery。
4. 桌面出现「驱动安装完成后继续.cmd」。只有驱动安装需要你手动操作，驱动重启应继续进入审计模式。
5. 驱动安装完毕运行该批处理。程序检查恢复文件和重启需求，执行 Sysprep /oobe /quit，之后配置专用的一次性 BCD WinPE 启动项并重启。
6. WinPE 离线使用 ImageX 捕获并验证单索引 install.wim。成功后才隐藏 GPT Recovery，并重启进入首次 OOBE。
7. 完成 OOBE 后检查 reagentc /info、F8「修复计算机」和完整还原流程，实际恢复验证必须在外部备份已完成的前提下进行。

四、失败保护
- 缺失光盘标记、WinRE、WinPE、盘符或分区结构时停止，不应强行继续。
- shrink.started 防止中断后重复收缩；若该标记存在，需人工查看日志及分区，不能反复运行。
- sealed.flag 防止重复 Sysprep；若 BCD 配置失败，请先修复再重启。
- 捕获失败时 WinPE 停止并保留日志，不格式化 Windows；若隐藏操作失败，也停止自动重启。
- 捕获成功不等于 Windows 7 F8 内置重装程序已经通过验证，更不等于包含 EFI 的整盘备份。

五、局限
- Recovery 32 GiB 是自定义值；若系统镜像过大，自动捕获会因空间不足而停止。
- 微软记录过部分 Windows 7/WinPE 3.0 环境下 ImageX 捕获失败；需针对错误修复，不能跳过校验。
- UEFI 光盘启动项保留与否由 UltraISO 最终镜像决定，脚本无法替代光盘启动实测。
- Windows 7 不保证原生 4Kn 磁盘启动；此方案针对 512n/512e。
- 隐藏分区不等于备份。另存 EFI + Windows + Recovery 的外部完整磁盘镜像。

Microsoft ImageX 3.0: https://support.microsoft.com/en-us/topic/imagex-exe-cannot-capture-an-image-in-windows-pe-3-0-on-a-computer-that-is-running-windows-7-or-windows-server-2008-r2-a134ac4c-89a2-8989-a3f7-b03eb4bdef8f
