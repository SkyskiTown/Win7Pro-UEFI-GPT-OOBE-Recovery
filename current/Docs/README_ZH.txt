Windows 7 Professional SP1 x64 | UltraISO + AIK 同盘自动审计部署
========================================================

使用范围：单硬盘、UEFI/GPT、Windows 7 专业版 SP1 x64。
版本状态：修复多处静态可确认的错误；未经 Windows 7 + TH67+ 实机端到端验证。正式覆盖重要数据之前必须先作外部整盘备份并验证恢复。

一、组件分工
Windows 7 提供 WinRE（Winre.wim）。Windows AIK 完整版提供 ImageX 等部署工具，SP1 补充包将 WinPE 基础映像更新至 3.1。本项目要求两者均安装，WinPE 3.1 实机捕获及恢复尚未验收。
使用 UltraISO 打开原版 Windows 7 ISO，手动合并准备好的文件目录，不使用 oscdimg 生成 ISO，也不在 DVD 中嵌套 AIK.iso。
光盘根目录保留 Windows 7 原始文件、Autounattend.xml、PrepareFactoryDisk.cmd、Win7MergedDisc.tag；AIK 原版文件位于 AIK 目录，额外恢复脚本位于 sources\$OEM$ 中。

二、制作电脑（Windows 11 x64；目标机才安装 Windows 7 Professional SP1 x64）
1. 在 Windows 11 x64 制作电脑下载两个简体中文 ISO（必须均为 zh-CN，不混用英文）：
   AIK 完整版 KB3AIK_CN.iso (1.7 GB): https://www.microsoft.com/zh-cn/download/details.aspx?id=5753
   SP1 补充包 waik_supplement_zh-cn.iso (1.4 GB): https://www.microsoft.com/zh-cn/download/details.aspx?id=5188
   用 UltraISO 把原版 AIK 光盘真实文件全部解压到 C:\Win7AIKSource，运行 StartCD.exe 安装 AIK，保留默认安装路径 C:\Program Files\Windows AIK。StartCD.exe 只是安装入口：如果位于 x64 子目录可保留原位置；如果没有 StartCD.exe，可通过原版 AIK 内的 wAIKAMD64.msi（根目录、x64 或 amd64）安装。制作脚本已兼容这些目录，并完整保留 AIK 原有文件。安装完后仍要检查 ImageX 和 copype.cmd。
   用 UltraISO 将补充包全部内容解压到 C:\Win7AIKSupplement，不要与 C:\Win7AIKSource 混合。以管理员身份打开 CMD，执行：
   xcopy "C:\Win7AIKSupplement\*" "C:\Program Files\Windows AIK\Tools\PETools\" /ERDY
   若 AIK 安装在其他位置，请替换目标路径。复制成功后检查基础映像：
   dism /Get-WimInfo /WimFile:"C:\Program Files\Windows AIK\Tools\PETools\amd64\winpe.wim" /Index:1
   必须显示 6.1.7601 (WinPE 3.1)，否则停止检查。补充包仅更新制作电脑，不需要另行复制到合并光盘；光盘 AIK 目录仍为完整原版 AIK 文件。
2. 将完整仓库解压到任意目录, 保留目录结构, 不要求固定路径。
3. 双击 current\Build\03_Rebuild_And_Verify_Win7_Deployment.cmd 并允许管理员权限。自动检查原版 AIK, 清理旧生成目录, 调用 00 和 01 并验证。全部驱动在审核模式手动安装。看到 PASS: CLEAN REBUILD AND FILE VERIFICATION COMPLETE. 后, 用原版 Windows SIM 验证两个应答文件; 存在错误时停止。
4. 用 UltraISO 打开原版 UEFI 可启动的 Windows 7 Professional SP1 x64 ISO。
5. 将 C:\Win7UltraISO_Additions 内的所有目录和文件合并到打开的 ISO 根目录（sources 子目录必须合并，不能替换）。
6. 核对根目录有 Win7MergedDisc.tag、Autounattend.xml、PrepareFactoryDisk.cmd、AIK；核对原版 sources\install.wim 未被覆盖。
7. 用 AIK 的 ImageX /info 核对 Windows 7 安装映像内部名称匹配应答文件的 Windows 7 PROFESSIONAL。
8. 检查 UEFI El Torito 光盘启动项仍存在，并在 UEFI 虚拟机测试启动。另存为新 ISO，由 UltraISO 刻录 DVD DL。
9. ISO 总容量必须小于实际 DVD DL 可刻录容量。只看文件夹名字不足以确认完整。

三、目标电脑的自动流程
安装前由 PrepareFactoryDisk.cmd 清空 Disk 0 并创建 EFI、MSR、Windows、Recovery 四个分区, 之后才安装系统。
1. 仅连接一块目标硬盘与 DVD 光驱，以 UEFI 方式启动光盘；安装应答文件自动清空磁盘 0。
2. Windows Setup 建立 ESP 100 MiB、MSR 128 MiB、Windows 剩余空间及末尾 32 GiB Recovery（Windows 7 默认 1 MiB 对齐）。
3. 安装完成自动进入 Audit Mode。脚本检查光盘、磁盘、WinRE、WinPE，映射安装前已创建的末尾 32 GiB Recovery，不再调整分区。
4. 桌面出现「驱动安装完成后继续.cmd」。使用 03 构建，手动安装全部驱动。
5. 驱动安装完毕运行该批处理。程序检查恢复文件和重启需求，执行 Sysprep /oobe /quit，之后配置专用的一次性 BCD WinPE 启动项并重启。
6. WinPE 离线使用 ImageX 捕获并验证单索引 install.wim。对最终 install.wim 使用 Windows 7 自带 REAgentC 脱机注册并检查路径, 成功后才隐藏 GPT Recovery, 并重启进入首次 OOBE。
7. 完成 OOBE 后检查 reagentc /info、F8「修复计算机」和完整还原流程，实际恢复验证必须在外部备份已完成的前提下进行。

四、失败保护
- 缺失光盘标记、WinRE、WinPE、盘符或分区结构时停止，不应强行继续。
- 分区在 windowsPE 阶段完成; 出错请检查 X:\FactoryDisk.log, 不要盲目重新启动清盘。
- sealed.flag 防止重复 Sysprep；若 BCD 配置失败，请先修复再重启。
- 捕获失败时 WinPE 停止并保留日志，不格式化 Windows；若隐藏操作失败，也停止自动重启。
- 捕获成功不等于 Windows 7 F8 内置重装程序已经通过验证，更不等于包含 EFI 的整盘备份。

五、局限
- Recovery 32 GiB 是自定义值；若系统镜像过大，自动捕获会因空间不足而停止。
- 微软记录过部分 Windows 7/WinPE 3.0 环境下 ImageX 捕获失败；补充包更新 PE 不等于修复 ImageX；需针对错误修复，不能跳过校验。
- UEFI 光盘启动项保留与否由 UltraISO 最终镜像决定，脚本无法替代光盘启动实测。
- Windows 7 不保证原生 4Kn 磁盘启动；此方案针对 512n/512e。
- 隐藏分区不等于备份。另存 EFI + Windows + Recovery 的外部完整磁盘镜像。

Microsoft ImageX 3.0: https://support.microsoft.com/en-us/topic/imagex-exe-cannot-capture-an-image-in-windows-pe-3-0-on-a-computer-that-is-running-windows-7-or-windows-server-2008-r2-a134ac4c-89a2-8989-a3f7-b03eb4bdef8f

原生恢复：控制面板的高级恢复方法 / F8 修复计算机中的重新安装 Windows；不使用自制还原程序。原生重装可能生成 Windows.old，不保证格式化 C 盘。脱机 REAgentC 调用及恢复尚需实机验证。

捕获及最终注册通过后, 删除专用捕获 BCD 对象和 FactoryTools, 将日志核对并转移至 C:\FactoryAutomation\Logs\FinalCapture, 删除临时识别标记, 再隐藏恢复分区。保留原生 WinRE 及 install.wim。清理失败停止, 不自动重启。实际清理待实机验证。

Windows 7 兼容性：安装前读取 Setup Panther UEFI 日志并执行单磁盘只读预检；审核和封装前使用 DiskPart 验证 GPT 分区类型与编号，避免 WMI 漏掉 MSR。ImageX 排除 FactoryAutomation。仅支持简中/英文 DiskPart 输出。旧版系统实际执行尚未验证。

Windows 7 PE 原版工具修订：03 会提示输入实际使用的 Windows 7 Professional SP1 x64 ISO 完整路径，只读提取 findstr.exe、fc.exe 和可用的语言资源，自动注入 CapturePE.wim，并生成光盘根目录 FactoryNative。必须将该目录随其他生成文件一并合并；不使用 Win11 的程序。实际 PE 会探测工具运行能力，失败即停止。无需手动复制工具。

SWM 源镜像：03 自动识别 sources\install.swm（或 install1.swm）及其完整分卷，验证分卷头和编号，用 Windows 11 DISM 导出单索引 Professional WIM，再用原版 ImageX 验证。若生成 C:\Win7UltraISO_Additions\sources\install.wim，在 UltraISO 编辑的新镜像中仅删除旧 sources\install*.swm，再合并全部生成文件（含新 install.wim）；保留 boot.wim、原始 ISO 及 UEFI 启动项。最终 DVD DL 容量需实际核对。普通 WIM 源无需替换。
