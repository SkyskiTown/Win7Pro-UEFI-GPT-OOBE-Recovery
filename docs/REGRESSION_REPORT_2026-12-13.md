# 2026-12-13 兼容性回归基线与原生验收

基线提交：`be47f5e9533abfaec38ba1a0b6fbcfd81e79f8e9`，PR #5 尚未合并。
实际运行：[静态检查](https://github.com/SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery/actions/runs/49069911910)；[回归检查](https://github.com/SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery/actions/runs/49069911902)。
两项 workflow 均成功，Windows/Linux job 均成功。Windows 日志包含 WIN7_PS2_CHECKS_COMPLETE、WIN7_PS2_CONTINUATION_COMPLETE、WIN7_PS2_AUDIT_COMPLETE。实际引擎为 PowerShell 2.0 / CLR 2.0，宿主为 Windows Server 2022，而非 Windows 7。

| 检查 | 结果 |
|---|---|
| Linux 与 Windows 源码回归 | 各 36 项通过 |
| CMD 基础运行 | 8 组通过 |
| 重建辅助函数 | 32 项通过 |
| 兼容性逻辑 | 44 项通过 |
| 清盘与分区控制流 | 21 场景通过，DiskPart 替身 |
| 捕获控制流 | 20 场景通过，原生工具替身 |
| PS2 基础兼容性 | 通过，实际旧引擎 |
| PS2 封装控制流 | 25 场景通过，原生工具替身 |
| PS2 审核初始化控制流 | 24 场景通过，原生工具替身 |
| 原生 AIK 测试脚本 | PS2 语法通过，未实际运行原生 AIK |

## 原生验收顺序（未执行）

1. 在 Windows 11 x64 制作主机安装简中 AIK + SP1 补充包；保留原 ISO 和 AIK 文件。03 自动调用 tests/test_native_aik.ps1，不需要手动运行。只有 WIN7_NATIVE_AIK_FIXTURE_COMPLETE 才通过该项。
2. 使用 03 重建，保留 C:\Win7Rebuild_Logs 的完整最新目录。核对 PE 3.1 x64、WIM boot index、各依赖文件及最终 SHA-256。
3. 使用原版 Windows SIM (WSIM) 打开实际 Professional SP1 x64 install.wim 对应的 catalog；必要时从复制到可写目录的 WIM 生成目录文件。分别打开 Autounattend.xml、OOBE_Unattend.xml，执行 Tools > Validate Answer File，保存验证结果。验证通过仅说明应答文件结构与组件目录匹配，不证明执行顺序。
4. UltraISO 保存为新 ISO，检查大小与 UEFI 引导，不直接覆盖原 ISO。使用隔离 UEFI VM（关闭 Secure Boot，只有一块空白、可丢弃的至少 128 GiB 虚拟磁盘，512 字节逻辑扇区，保留快照），先验证 DVD/ISO 引导。
5. 检查 Setup PE 实际 Panther 日志与 DiskPart 输出、预先创建四分区、自动 Audit Mode、手动驱动、REAgentC 启用标志及日志。然后运行桌面继续入口一次。保存最终捕获日志、BCD、分区信息。
6. 移除 ISO，完成首次 OOBE，建立测试账户及可丢弃数据。使用外部备份与 VM 快照作为保障，实际测试 F8 以及控制面板原生重装。确认恢复后驱动状态、OOBE、Windows.old 行为、隐藏分区与再次恢复能力。失败时停止，记录具体阶段。

未验证的关键点包括 Windows 11 制作主机实际 DISM/AIK 挂载、WSIM、实际 UEFI PE 启动、旧版 DiskPart 本地化输出、脱机 REAgentC、原生 WinRE 无 DVD 完整恢复。不能将 CI 成功解释为上述项目通过。不得在重要数据磁盘上测试。

后续更新：03 集成原生 AIK 验收，自动定位源码。集成后旧模拟测试误把挂载状态文本用作 AIK 成功标志，导致运行失败；需针对两个调用分别模拟并保持失败拦截。此前错误限制 Win7 SP1 x64 制作主机已撤销。制作主机为 Windows 11 x64，目标机为 Windows 7 SP1 x64；目标机 PowerShell 2.0 兼容性检查与制作主机 AIK 原生工具检查独立。
