# Windows 7 自动部署与 OOBE 恢复项目测试报告（2026-12-02）

## 结论

**非破坏性回归：通过。完整部署与出厂恢复：未验证，不可判定为通过。**

本次针对 GitHub 提交 `c59c95eafb8834aef6906499d01390d33f137098` 增加了 Linux + Windows 的测试套件。真实的 Windows 7 安装程序、Windows AIK、DVD DL、TH67+ UEFI 固件、目标硬盘和 WinRE 恢复环境并未在测试环境提供，因此不可能宣称已完成实机端到端验证。

## 实际运行的检查

| 测试环境 | 测试内容 | 结果 | 证据 |
| --- | --- | --- | --- |
| Ubuntu GitHub Actions | 32 项跨文件与部署配置回归断言 | 32/32 通过 | [Regression run](https://github.com/SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery/actions/runs/46788082844) |
| Windows Server 2022 GitHub Actions | 同样 32 项源码回归断言 | 32/32 通过 | 同上 |
| Windows Server 2022 | 两份 PowerShell 脚本使用 Windows PowerShell 5.1 解析器解析，**不执行脚本** | 2/2 通过 | 同上 |
| Windows Server 2022 | 使用虚构文件目录实际调用 `01_Verify_Staging_For_UltraISO.cmd`，包含 7 组成功/失败场景 | 7/7 通过 | 同上 |
| GitHub Actions | 既有 `tests/test_static.py` 工作流 | 通过 | [Static run](https://github.com/SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery/actions/runs/46788082826) |

其中 Windows CMD 测试实际覆盖：正常和缺失目录、5 种 AIK 安装入口位置、缺失光盘标记、缺失回答文件、缺失 AIK 安装入口、缺失各必要部署文件、空的 WinPE WIM 文件。

这部分调用真实 Windows `cmd.exe`，**但使用安全的模拟源文件**，没有运行真实 AIK、清盘或修改系统启动配置。

## 功能逐项情况

| 功能 | 静态检查 | 真实功能测试 | 状态 |
| --- | --- | --- | --- |
| `Autounattend.xml` XML 格式与专业版映像名 | 已检查 | Windows 7 Setup 未运行 | 待实机 |
| EFI 100 MiB / MSR 128 MiB / Windows / Recovery 分区规划 | 已检查命令及分区索引 | 未真实分区 | 待实机 |
| Windows 7 默认 1 MiB 对齐 | 检查了偏移校验逻辑 | 未读取真实 Win7 分区偏移 | 待实机 |
| UltraISO 合盘文件准备 | 已检查复制依赖 | 缺少原始 AIK、Windows 7 ISO，未执行 ImageX/Copype | 待素材与实测 |
| 合盘准备目录验证 | 已检查逻辑 | 在 Windows 2022 实际执行模拟目录批处理 | **测试通过（模拟数据）** |
| DVD DL 容量、刻录、UEFI El Torito 引导 | 文档检查 | 未制作真实 DVD | 待实机 |
| 安装完毕自动进入 Audit Mode | 检查了 `Reseal=Audit` | 未运行 Win7 OOBE | 待实机 |
| 自动创建 Recovery 并注册 WinRE | 检查了流程与前置条件 | DiskPart/REAgentC 未执行 | 待实机 |
| 桌面“驱动安装完成后继续.cmd” | 检查了文件依赖 | 未在 Win7 Administrator 审计会话点击 | 待实机 |
| 驱动安装与重启后继续 | 检查了错误/状态标记 | 缺少目标主板驱动与 Win7 | 待实机 |
| `Sysprep /oobe /quit` | 检查了调用与先后关系 | 未真正执行 Sysprep | 待实机 |
| 一次性 WinPE UEFI BCD 启动 | 检查 BCD 选项、独立 RAMDisk | 没有修改真实 BCD | 待实机 |
| ImageX 离线捕获与 WIM 验证 | 检查脚本及失败路径 | 没有在 WinPE 3.0 捕获真实系统 | 待实机 |
| GPT Recovery 隐藏并回到 OOBE | 检查了命令先后 | 未在真实硬盘执行 | 待实机 |
| F8 → WinRE → 从自定义镜像还原到 OOBE | 仅有目标逻辑 | **未做恢复操作** | **关键阻塞** |

## 仍应重视的风险

1. **最高优先级：恢复镜像能否被 Windows 7 内置恢复界面实际调用。** `reagentc /setosimage` 注册及保存 `install.wim`，并不能证明已经实现真正的一键出厂恢复；有可能仍需要修复引导或额外的 OEM 恢复配置。
2. **UEFI/BCD/WinPE 3.0 兼容性。** Windows 2022 上解析 PowerShell 不等于验证 Windows 7 PowerShell 2.0、TH67+ 固件和 WinPE 一次性 RAMDisk 启动。
3. **分区与硬盘数据安全。** `WillWipeDisk=true` 将清除 Disk 0；DiskPart、盘符分配和 32 GiB Recovery 的容量都只能在隔离测试盘中验收。
4. **制作环节依赖微软原版文件。** 没有完整的 Windows 7/AIK 安装文件，无法运行 ImageX 的真实捕获或检验 ISO 的完整 UEFI 启动项。
5. **错误后的人工恢复。** 当前脚本通过标记阻止重复收缩和二次 Sysprep，但 BCD 构建中途失败时未提供自动事务回滚，应保留可启动外部修复介质。

## 正式使用验收条件

在**无重要数据的测试硬盘或 UEFI 虚拟机**中验证：
- 实际生成 DVD DL ISO，确认 EFI 引导记录、专业版 WIM 名称、完整 AIK 和容量；
- 安装到真实 GPT 盘后检查偏移、四分区、自动 Audit、驱动安装重启；
- 运行桌面继续脚本，检查 Sysprep、一次性 WinPE 启动、WIM 捕获、Recovery 隐藏及重新进入 OOBE；
- 在已完成外部整盘备份的情况下进行一次真正的 F8 恢复，检查能否还原到**已安装驱动、未创建账户的 OOBE**；
- 再验证外部完整磁盘备份可以在 EFI/系统损坏后还原。

**验收前不要在唯一有重要数据的硬盘上无备份运行。**

## 新增测试文件

- `.github/workflows/regression.yml`
- `tests/test_regression.py`
- `tests/parse_powershell.ps1`
- `tests/run_windows_smoke.py`

这些测试不需要微软镜像，不会执行任何写磁盘或修改系统引导的命令。
