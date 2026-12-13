# Windows 7 Professional SP1 x64 自动部署与 OOBE 出厂恢复

本仓库用于在一台只有一块内部硬盘的电脑上，使用 **DVD DL 安装光盘、UEFI/GPT、Windows 7 Professional SP1 x64** 部署系统，并在安装驱动后制作可供恢复的 OOBE 系统映像。

**光盘使用 UltraISO 制作、保存和刻录。** Windows 7 安装文件与 Windows AIK 光盘的**实际文件目录**会合并到同一张 DVD DL；不会在光盘中再放一个 `AIK.iso`，也不使用部署脚本生成 ISO。

> **部署状态：尚未完成 Windows 7 / UEFI 实机端到端验证。** 目前已通过 GitHub 上的静态检查、非破坏性完整流程模拟测试，以及 Windows Server 2022 上实际 PowerShell 2.0 / CLR 2.0 的专项测试，不代表安装、WinPE 自动启动、ImageX 捕获和 F8 出厂恢复都已在实机成功运行。
>
> **数据安全：** `Autounattend.xml` 在 windowsPE 阶段调用 `PrepareFactoryDisk.cmd`，脚本会清空 **Disk 0** 的全部现有分区和数据。请先制作可从外部介质恢复的完整磁盘备份，确保磁盘 0 就是目标硬盘，再使用此部署光盘。

**历史回归测试（不含本次原生恢复修改）：** Linux 与 Windows 各 32 项源码检查通过，Windows CMD 模拟目录测试 7 组通过，PowerShell 语法解析 2 份通过。**Win7 实机安装及恢复仍未验收。** 详细结果见 [2026-12-02 测试报告](docs/REGRESSION_REPORT_2026-12-02.md)。

## 1. 预期结果与完整流程

1. 从 DVD DL 以 **UEFI 模式**启动 Windows 7 安装程序。
2. Windows Setup 在 windowsPE 阶段自动创建 EFI、MSR、Windows、Recovery 四个 GPT 分区，再安装 Windows 7 Professional SP1 x64。
3. 安装完成后 **自动进入审计模式（Audit Mode）**，不需要在 OOBE 手动按 `Ctrl + Shift + F3`。
4. 审计初始化程序检查安装光盘、四个现有分区、WinRE 和 WinPE 文件，将已有 Recovery 映射为 R: 并准备恢复工具，不再收缩或创建分区。
5. 本次 TH67+ 部署使用通用模式，手动安装全部驱动。
6. 驱动安装完成后，双击审计模式桌面的 **`驱动安装完成后继续.cmd`**。
7. 脚本执行 Sysprep，准备回到 OOBE，并设置下一次启动临时进入专用 WinPE。
8. 专用 WinPE 离线捕获并验证带 Professional 版本标记的 `install.wim`，使用 Windows 7 自带 REAgentC 对脱机系统重新登记最终镜像并检查路径，成功后隐藏 Recovery 分区，再重启进入 Windows 7 的首次 OOBE。
9. 完成首次设置后，核对 WinRE 注册信息，并在已有外部备份的前提下实际测试系统恢复。

第 5 步为手动驱动阶段，封装前仍须实机验收。**若出现检查失败、驱动要求重启、UEFI 启动异常或镜像恢复异常，流程会需要人工排查；“预定自动化”不等于已经验证可无人值守完成。**

## 2. 使用条件

| 项目 | 要求 |
| --- | --- |
| Windows | **Windows 7 Professional SP1 x64** 原版安装文件 |
| 启动 | UEFI + GPT；确认以 UEFI 光驱启动项进入安装程序 |
| 安装介质 | 一张容量足够的 **DVD DL**，由 UltraISO 编辑和刻录 |
| 磁盘 | 目标电脑只有一块内部系统硬盘，安装目标为 **Disk 0** |
| 部署工具 | **简体中文版 Windows 7 AIK 完整版 + 简体中文版 Windows 7 SP1 AIK 补充包**，在 Windows 11 x64 制作电脑上安装，使用 WinPE 3.1 |
| AIK 光盘文件 | 提取为真实文件目录，放入合并光盘的 `AIK\` 文件夹 |
| 制作电脑 | **Windows 11 x64**；使用系统自带 Windows PowerShell 5.1，无需安装 PowerShell 2.0 |
| 部署目标机 | Windows 7 Professional SP1 x64，UEFI/GPT，审核模式手动安装全部驱动 |
| Recovery | 计划保留 **32 GiB**；空间不足会导致镜像捕获停止 |
| 磁盘扇区 | 方案针对 512n / 512e；不将原生 4Kn 硬盘视为已支持 |
| 恢复保障 | 事先做好外部完整磁盘备份，不以隐藏 Recovery 替代备份 |

Windows 7 SP1 自带基于 WinPE 3.1 的 `Winre.wim`。本项目要求先安装 AIK 完整版，再应用 SP1 补充包，以生成 WinPE 3.1 捕获环境。ImageX 等工具仍来自 AIK 完整版；补充包并非独立安装程序。此要求是本项目的部署约定，不是微软对所有 SP1 部署的强制要求。WinPE 3.1 实机捕获与恢复尚未验收。

## 3. 分区规划

| 物理顺序 | 分区 | 容量 | 格式 / 用途 |
| --- | --- | --- | --- |
| 1 | EFI System (ESP) | 100 MiB | FAT32；UEFI 启动 |
| 2 | Microsoft Reserved (MSR) | 128 MiB | GPT 保留分区 |
| 3 | Windows | 扣除 32 GiB Recovery 后的剩余空间 | NTFS；系统分区 C: |
| 4 | Recovery | 32 GiB（自定义） | NTFS；WinRE、捕获工具、出厂恢复 WIM |

四个分区均在 windowsPE 安装阶段创建。应答文件调用 DVD 根目录的 `PrepareFactoryDisk.cmd`，先格式化尚未安装系统的 Windows 分区，预留 32 GiB 并创建末尾 Recovery；之后才向分区 3 安装 Windows。使用默认 1 MiB 对齐。审核模式只检查布局和映射已有分区，不再调整容量。新布局尚未通过 Win7 Setup 实机测试。

32 GiB 并不是微软 Windows 7 的默认恢复容量。若驱动、组件或后续改动较多，最终镜像可能超过可用空间；需根据镜像大小重新评估。

## 4. 制作 Windows 7 + AIK 合并光盘

### 4.1 下载并安装简体中文版 AIK 完整版及 SP1 补充包

本项目要求两份 ISO 均为简体中文（zh-CN），不得混用英文版。DISM `/English` 仅用于解析输出，不改变映像语言。

使用 Windows 11 x64 制作电脑，准备原版 Windows 7 Professional SP1 x64 安装 ISO（保留其启动信息）、UltraISO，以及以下两个简体中文 ISO：

| 下载项目 | 文件名 | 微软官方下载 |
| --- | --- | --- |
| Windows 7 AIK 完整版（1.7 GB） | `KB3AIK_CN.iso` | [下载](https://www.microsoft.com/zh-cn/download/details.aspx?id=5753) |
| Windows 7 SP1 AIK 补充包（1.4 GB） | `waik_supplement_zh-cn.iso` | [下载](https://www.microsoft.com/zh-cn/download/details.aspx?id=5188) |

#### 第一步：安装 AIK 完整版

用 UltraISO 打开 `KB3AIK_CN.iso`，将其**全部真实文件和文件夹**提取到：

```text
C:\Win7AIKSource
```

例如，以下任一位置均可：

```text
C:\Win7AIKSource\StartCD.exe
C:\Win7AIKSource\x64\StartCD.exe
C:\Win7AIKSource\wAIKAMD64.msi
C:\Win7AIKSource\x64\wAIKAMD64.msi
C:\Win7AIKSource\amd64\wAIKAMD64.msi
```

如果 `StartCD.exe` 不存在，但有 `wAIKAMD64.msi`，可以使用对应的 MSI 安装 Windows 7 AIK（需保留 CAB 等配套文件）。**不需要补造 `StartCD.exe`**。准备脚本会检查上述位置，并把 `C:\Win7AIKSource` 的原有完整目录结构复制到光盘 `AIK` 目录。

注意：`StartCD.exe` 的位置本身不能证明安装介质是 Windows 7 AIK。还需确认制作电脑安装后存在 AIK 的 `copype.cmd` 与 `Tools\amd64\imagex.exe`。不要仅把 AIK 的 ISO 文件复制到这个目录。

运行原版 AIK 的 `StartCD.exe`，选择安装 Windows AIK，保留默认安装路径 `C:\Program Files\Windows AIK`。安装后保留 `C:\Win7AIKSource`，不要将补充包文件覆盖到该目录。

#### 第二步：应用 SP1 AIK 补充包

用 UltraISO 打开 `waik_supplement_zh-cn.iso`，将其全部内容提取到单独的 `C:\Win7AIKSupplement`（应直接包含补充包原有目录，不要多套一层 ISO 文件夹）。右键以管理员身份运行命令提示符（CMD），执行：

```cmd
xcopy "C:\Win7AIKSupplement\*" "C:\Program Files\Windows AIK\Tools\PETools\" /ERDY
```

若 AIK 安装在其他位置，请将命令中的目标路径替换为实际安装目录下的 `Tools\PETools`。补充包没有独立的安装程序；它用于更新已安装的 WinPE 文件。若复制报错，先解决错误再继续。

检查 AMD64 WinPE 基础映像版本：

```cmd
dism /Get-WimInfo /WimFile:"C:\Program Files\Windows AIK\Tools\PETools\amd64\winpe.wim" /Index:1
```

版本应为 `6.1.7601`（WinPE 3.1）。如显示 `6.1.7600`，说明仍是 WinPE 3.0，请检查补充包复制位置和 AIK 实际路径，不要继续制作。

**合并光盘中 `AIK\` 仍只保留完整的原版 AIK 安装文件。** SP1 补充包用于更新制作电脑，不另行复制到合并光盘；生成的 `CapturePE.wim` 会包含更新后的 PE 基础映像。请保留下载的两个 ISO 以备重新制作。

### 4.2 生成待合并文件

将 main 分支完整压缩包解压到任意目录，保留原有目录结构，无需重命名或移动到固定路径。

在 Windows 11 x64 制作电脑上，**只需双击 `current\Build\03_Rebuild_And_Verify_Win7_Deployment.cmd`**。03 自动进行原生 AIK 检查、清理旧生成文件、调用 00/01 并验证；无需单独执行任何测试脚本。

### 一键清理、重新生成及验证

解压完整仓库到任意位置。安装 AIK 完整版并应用 SP1 补充包后，双击 `current\Build\03_Rebuild_And_Verify_Win7_Deployment.cmd` 并允许管理员权限。脚本根据自身位置寻找项目文件，自动运行原生 AIK 检查及 00、01。

**注意：** 脚本会删除 `C:\Win7UltraISO_Additions`、`C:\Win7FactoryPEBuild`、`C:\Win7CapturePE_Backups` 三个生成目录；不要将个人文件存入这些目录。源 AIK、项目源码和原版 ISO 不属于清理范围。若存在已挂载 WIM，脚本会在清理前停止。

历史记录：2026-12-07 在 Windows 11 23H2 对旧版构建脚本进行过实际构建测试。当前版本继续以 Windows 11 x64 为制作主机，目标系统为 Windows 7 Professional SP1 x64。原版 AIK 是否在当前制作主机正常工作，以 03 自动运行的原生工具检查为准；历史测试不代表当前版本已经完整通过。

看到 `PASS: CLEAN REBUILD AND FILE VERIFICATION COMPLETE.` 后，先用原版 Windows SIM 验证两个应答文件，再继续下方 UltraISO 合并步骤。

### Windows 7 原版命令工具自动补全

03 构建时会要求输入本次实际使用的 Windows 7 Professional SP1 x64 ISO 完整路径。它只读识别原版 WIM 或 SWM；对于 SWM，先用原版 ImageX 临时导出完整 WIM（仅制作阶段使用，随后删除），再只读挂载，自动提取 Windows 7 AMD64 的 `findstr.exe`、`fc.exe` 和可用的 MUI 资源，注入捕获 PE 并生成光盘根目录 `FactoryNative`；不会复制 Win11 版本。请将该目录随其他生成文件全部合并。实际 WinPE 中还会执行命令探测，失败即停止。不要手动跳过校验。

### 4.3 使用 UltraISO 合并并刻录

1. 用 **UltraISO** 打开原版 **Windows 7 Professional SP1 x64** 安装 ISO。
2. 将 `C:\Win7UltraISO_Additions` 内部的**所有文件和目录**，加入已打开 ISO 的对应目录。
3. 遇到已有的 `sources\` 目录，选择**合并目录内容**；不要覆盖或删除原版的 `sources\install.wim` 或完整 `install*.swm` 分卷、`boot.wim` 或其他安装文件。
4. 核对新的 ISO 根目录含有 `Autounattend.xml`、`PrepareFactoryDisk.cmd`、`Win7MergedDisc.tag` 和 `AIK\`。确认 `AIK\` 下是展开的真实文件，而非 `AIK.iso`。
5. 检查 ISO 仍保留 UEFI 光盘启动所需的 El Torito 启动信息。用 ImageX 的 `/info` 核对 `sources\install.wim` 或首个 SWM 中的专业版映像名称与应答文件的 `Windows 7 PROFESSIONAL` 一致。
6. **另存为新的 ISO**，不要覆盖原版 ISO。
7. 核对新 ISO 的实际大小未超过 DVD DL 的可刻录容量，并在 UEFI 虚拟机测试是否能启动安装环境。
8. 使用 UltraISO 的 **「工具 → 刻录光盘映像」** 将新 ISO 刻录到 DVD DL，完成后校验光盘内容。

合并后的关键目录示意：

```text
DVD ROOT/
├── boot/                          (Windows 7 原版)
├── efi/                           (Windows 7 原版)
├── sources/
│   ├── boot.wim                   (保留原版)
│   ├── install.wim 或 install*.swm (保留原版)
│   └── $OEM$/
│       └── $1/
│           └── FactoryAutomation/
│               ├── AuditStart.cmd
│               ├── AuditInitialize.ps1
│               ├── Continue_After_Drivers.cmd
│               ├── ContinueAfterDrivers.ps1
│               ├── OOBE_Unattend.xml
│               ├── CapturePE.wim
│               └── boot.sdi
├── support/                       (Windows 7 原版)
├── AIK/                           (完整展开的 AIK 原版文件目录)
├── setup.exe                      (Windows 7 原版)
├── Autounattend.xml
├── PrepareFactoryDisk.cmd
└── Win7MergedDisc.tag
```

**不要通过重新打包普通数据文件的方式丢失原版光盘的 UEFI 启动记录。** 即使 ISO 中存在 `efi\` 目录，也不代表光盘已经可以 UEFI 启动。

## 5. 在目标电脑上安装

### 5.1 安装前检查

在 BIOS/UEFI 中确认硬盘运行模式及光驱启动模式，尽量使用 AHCI，并选择带有 **UEFI** 标识的 DVD 光驱启动项。Windows 7 的基础显示环境可能需要兼容支持，具体以主板和显卡的实际启动能力为准。

仅连接准备安装系统的一块内部硬盘与光驱。DVD 光驱通常**不会**计入 DiskPart 的 Disk 0，但应确保没有额外连接 USB 移动硬盘或其他可能被识别为磁盘的设备。

**安装程序将清空 Disk 0。** 若不确定目标磁盘编号和型号，应先在 Windows 安装环境使用 `Shift + F10`、`diskpart`、`list disk`、`detail disk` 检查，不要直接启动无人值守清盘流程。

### 5.2 自动安装与审计模式

从已制作的 DVD DL 以 UEFI 方式启动后，应答文件预计会自动完成系统分区创建及专业版安装。安装结束后，由 `oobeSystem` 的 `Reseal = Audit` 设置直接进入审计模式。

`AuditInitialize.ps1` 会进行前置检查，映射安装前已创建的末尾 Recovery 分区并注册恢复映像，不创建或调整分区。日志默认保存在：

```text
C:\FactoryAutomation\Logs
```

如果初始化失败，应检查 `audit-console.txt` 和相关日志，**不要反复执行分区操作**；审核脚本不会收缩 C 盘或新建分区；若布局不符则停止。安装阶段的错误请检查 WinPE 的 `X:\FactoryDisk.log`，不要盲目重新启动清盘。

### 5.3 安装驱动：全部手动安装

审核模式下全部驱动由用户手动安装。项目不提供自动驱动安装脚本或驱动包，不注入第三方驱动，也不自动运行驱动安装程序。

进入审计模式后，安装主板芯片组、存储控制器、网卡、声卡、显卡等必要驱动。需要重启时先完成重启，确保设备管理器无待处理的必要驱动问题。

桌面预计会出现：

```text
驱动安装完成后继续.cmd
```

此入口由审计初始化脚本创建。**仅在驱动全部装好、已完成必要的重启、没有待处理的 Windows 更新重启时运行。**

### 5.4 自动封装、捕获与返回 OOBE

运行桌面继续批处理后，程序将执行以下操作：

1. 检查审计初始化标记、Recovery 所需文件、分区结构及重启状态。
2. 通过 Sysprep `/oobe /quit` 封装系统，保留本机驱动配置；针对同一台机器恢复，不执行 `/generalize`。
3. 创建专用的 BCD WinPE 启动项，使用**独立的 RAMDisk 选项**，并配置一次性启动。
4. 重新启动进入专用 WinPE，通过 ImageX 捕获已准备的 Windows 分区为 `install.wim`，检查结果。
5. 镜像捕获成功后，修改 GPT Recovery 类型及隐藏属性，随后重启，使用户进入首次 OOBE。

**只有捕获和必要检查成功时才应继续后续操作。** 如果出现 BCD、WinPE 或 ImageX 错误，应停下检查日志，不要靠重复运行 Sysprep 或覆盖恢复分区尝试修复。

## 6. 完成后验证

本项目的恢复入口为 Windows 7 自带“重新安装 Windows”，不是自制还原程序。控制面板 → 系统和安全 → 备份和还原 → 恢复系统设置或计算机 → 高级恢复方法，及 F8 → 修复计算机，均需验证无需光盘即可使用隐藏分区的定制 install.wim。原生重装可能生成 Windows.old，并不等同于格式化 C 盘或恢复整个磁盘。

Windows 7 使用 `reagentc /setosimage /path R:\RecoveryImage`（不使用新版 /index 参数）；捕获后在 PE 中调用目标系统自带 REAgentC 并使用 `/target W:\Windows`。该脱机调用、Sysprep 后注册保留和 OOBE 后实际恢复仍需 Windows 7 SP1 实机验证。暂存原版 WIM 仅用于捕获前登记，最终镜像登记失败则不隐藏、不重启。参考：[Windows 7 REAgentC 实践](https://goxia.maytide.net/read.php/1400.htm)。

完成 Windows 7 首次 OOBE 并进入桌面后，以管理员权限执行：

```cmd
reagentc /info
```

随后测试重启时的 **F8 → 修复计算机** 是否能正常进入 WinRE；再核对恢复选项是否能使用恢复分区中的定制镜像。

**特别注意：** `reagentc /setosimage` 的登记结果、ImageX 捕获成功以及 F8 菜单显示，均**不等于**已经验证了从该镜像完整恢复 Windows。需要在外部整盘备份可用、数据可承受被清除的条件下进行一次真实恢复测试，确认恢复后的状态确实是**已安装驱动、尚未创建账户的 OOBE**。

这份 WIM 主要用于系统分区恢复，**不包括 EFI 分区的完整磁盘备份**。应额外保留 EFI + Windows + Recovery 的独立整盘备份。

## 7. 失败与故障排查

| 症状 | 优先检查 |
| --- | --- |
| 无法从 DVD 以 UEFI 启动 | UltraISO 保存后的 El Torito UEFI 光盘启动项、主板 UEFI/CSM、刻录质量 |
| 安装时提示找不到映像 | `sources\install.wim` 未覆盖、专业版映像内部名称是否正确 |
| 审计初始化失败 | `C:\FactoryAutomation\Logs\audit-console.txt`、光盘标记、WinRE、磁盘与分区编号 |
| 安装阶段分区失败 | 检查 X:\FactoryDisk.log、UEFI 启动及磁盘现状，禁止盲目重试 |
| 桌面继续脚本失败 | `continue-console.txt`、未完成的重启、Sysprep 日志 |
| WinPE 无法自动启动 | UEFI BCD 加载、WinPE WIM、`boot.sdi` 和内部分区路径 |
| ImageX 捕获失败 | 专用 WinPE 中的 `capture.log`、Recovery 剩余空间和微软记录的旧版 ImageX/WinPE 3.0 故障（升级 PE 不代表 ImageX 已修复） |
| F8 恢复无效 | `reagentc /info`、WinRE 的 BCD 配置、恢复映像路径和 WinRE 向导支持情况 |

失败时应先保存相关日志。**不要通过反复启动无人值守安装、反复运行 Sysprep 或手动删除恢复分区来尝试修复。**

## 8. 仓库文件与历史版本

| 目录或文件 | 说明 |
| --- | --- |
| [current/Build/](current/Build/) | UltraISO 光盘文件准备与静态检查脚本 |
| [current/Payload/](current/Payload/) | 应答文件、审计初始化、驱动后继续及 WinPE 捕获脚本 |
| [current/Docs/README_ZH.txt](current/Docs/README_ZH.txt) | 简体中文纯文本部署说明，继续保留 |
| [current/Docs/README_EN.txt](current/Docs/README_EN.txt) | 英文纯文本部署说明 |
| [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) | 已处理的问题与仍需实机验证的项目 |
| [docs/TEST_CHECKLIST.md](docs/TEST_CHECKLIST.md) | 测试清单 |
| [docs/FIX_LOG_2026-11-27.md](docs/FIX_LOG_2026-11-27.md) | 修订记录 |
| [tests/test_static.py](tests/test_static.py) | 静态检查 |
| [archive/deployment-packages/](archive/deployment-packages/) | 历史部署包，供回滚和比对 |
| [archive/Windows-8.1-registry/](archive/Windows-8.1-registry/) | 此前 Windows 8.1 注册表文件备份 |

`SHA256SUMS.txt` 仅记录未修改的历史归档文件校验值。GitHub 的源码提交历史可用于核对当前脚本版本。

---

## 安全与支持说明

本项目是个人怀旧系统部署方案，不是微软官方 OEM 一键恢复工具。Windows 7 已结束安全支持，建议仅在可信或隔离的局域网环境使用，避免暴露管理服务、在其中操作敏感账户或依赖其承担重要数据的唯一存储职责。

**开始正式使用前，请先完成 UEFI 启动、磁盘分区、审计模式、一次性 WinPE 启动、ImageX 捕获、F8 恢复以及外部整盘恢复测试。** 详见 [已知问题与验证事项](docs/KNOWN_ISSUES.md)。

### 捕获临时文件清理

最终 WIM 注册及路径验证成功后，在 PE 中通过 EFI 分区的明确 BCD 存储路径仅删除两个私有捕获启动对象，保留原生 WinRE 启动对象与 RAMDisk 配置。随后删除 Recovery 内临时 FactoryTools 和识别标记，将部署日志逐个核对后移至 Windows 分区的 `C:\FactoryAutomation\Logs\FinalCapture`，再移除恢复分区盘符并隐藏。未捕获进 WIM 的最终日志只存在于本次安装的系统中。任何清理失败均停止自动重启；不得盲目重跑捕获。实际 ESP 访问、BCD 删除及 RAM 中运行的 PE 文件清理仍需实机验证。最终恢复分区仅保留原生 WinRE、RecoveryImage 和文件系统自身管理文件。

### Windows 7 兼容性修订（待旧版环境验证）

安装前使用 Win7 Setup Panther 日志的 UEFI 检测记录，不依赖较新的 PEFirmwareType；DiskPart 只读预检确认单磁盘、Disk 0、已知内部总线类型，否则拒绝清盘。审核阶段和封装前使用 DiskPart 读取四个 GPT 分区及类型，不再依赖 WMI 返回 MSR。仅支持简中/英文 DiskPart 输出；日志或格式异常即停止。ImageX 配置排除 C:\FactoryAutomation；最终安装仍保留诊断日志，恢复镜像不包含部署目录。Windows 7 原生脱机 REAgentC 有历史资料示例，但具体 PE 运行及恢复仍未验证。仍需使用 Windows 7 SP1 + WinPE 3.1 + WSIM 完成实际测试。

第二轮兼容性核查：使用 Win7 的数字启用标志（Windows RE enabled / Setup enabled，简中对应字段），在捕获前检查脱机配置，最终注册后再次检查路径，并删除原安装中的临时 PE/SDI 副本。参考 Win7 OEM 实验文档第22页：https://www.shiningintl.com/wp-content/uploads/2017/10/Creating-a-Windows-7-Hard-Disk-Recovery-Solution-shiningintl.pdf 。模拟报告不证明原生 REAgentC 能在本项目 WinPE 内成功执行。

### 原生 AIK 检查（已集成到 03）

03 在清理旧生成目录前自动使用 Windows 11 自带的 Windows PowerShell 5.1 调用 `tests/test_native_aik.ps1`，验证 Win7 原版 ImageX 捕获/应用、生产排除规则及 SHA-256。失败时停止，不删除旧生成目录。详细结果写入 `C:\Win7Rebuild_Logs` 下本次日志目录的 `native-aik.txt`。无需手动执行该测试。GitHub CI 不代替 Windows 11 上真实 AIK 工具运行或 Windows 7 目标机验收。目标机脚本仍以 PowerShell 2.0 为兼容基线。

### 当前回归基线与后续验收

[2026-12-13 实际 CI 测试记录](docs/REGRESSION_REPORT_2026-12-13.md)（提交 `be47f5e`，不是原生 Win7 实机结果）。[验收清单](docs/TEST_CHECKLIST.md) 区分已通过的 CI 与未执行的实机验证。历史兼容性合并记录：[PR #5](https://github.com/SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery/pull/5)。

### SWM 光盘兼容

保留原始 WIM 或 SWM 全部分卷，不替换、不重新拆分，也不在光盘放置额外合并镜像。即使 UltraISO 输出 SWM，安装前检查接受该格式；审核模式验证分卷，并用随 OEM 载荷提供的原版 Windows 7 ImageX 自动导出完整的恢复分区 install.wim。最终出厂捕获和原生恢复仍使用单文件 WIM。Windows 7 实机验收尚未完成。
