# Windows 7 Professional SP1 x64 · UEFI/GPT 自动部署与 OOBE 恢复

这是私人项目的**源码与历史文件备份仓库**，归档 Windows 7 Professional SP1 x64 的 DVD DL / UltraISO 安装介质、自动进入审计模式、安装驱动后继续部署、WinRE 与恢复镜像相关脚本。

> **状态：尚未完成实机端到端验证。** 这里备份的是各次讨论时生成的原始脚本及压缩包，不代表已经实现可可靠使用的一键出厂恢复。尤其是磁盘清除、恢复分区、BCD 与 Sysprep 操作，必须先用虚拟机或测试磁盘验证。

## 已决定的部署要求

- Windows 7 Professional SP1 64 位，通过 DVD DL 安装。
- UEFI + GPT，安装硬盘为 Disk 0（仅一块硬盘）。
- EFI 100 MiB、MSR 128 MiB、Windows 占剩余空间；审计模式下收缩 C:，在尾部建立自定义 Recovery（计划容量 32 GiB）。
- 使用 Windows 7 Setup / DiskPart 默认的 1 MiB 边界对齐，不额外指定 `align=1024`。
- 安装完成后自动进入 Audit Mode，只在驱动安装环节人工操作；审计桌面提供 `驱动安装完成后继续.cmd`。
- 目标是离线捕获安装驱动后、未完成首次用户设置的 Windows OOBE 状态，并存入隐藏 Recovery 分区。
- 将 Windows 7 和 Windows 7 AIK 的**真实文件目录**合并在一个 ISO 中，使用 **UltraISO** 打开原版 Win7 ISO、添加文件并另存后刻录；不嵌套 `AIK.iso`，也不由脚本生成 ISO。
- WinRE 本身来自 Windows 7；AIK 提供 WinPE、ImageX 和部署工具。

## 仓库结构

| 路径 | 内容 |
| --- | --- |
| [`current/`](current/) | 最近一版 UltraISO 方案解包后的可编辑文件，按原文件字节保存 |
| [`archive/deployment-packages/`](archive/deployment-packages/) | 本对话中全部可用的 Windows 7 历史部署 ZIP（含最新版本原始 ZIP） |
| [`archive/Windows-8.1-registry/`](archive/Windows-8.1-registry/) | 同一讨论中的 Windows 8.1 注册表文件，作为独立历史材料备份 |
| [`docs/`](docs/) | 使用说明、版本状态、测试清单 |
| [`SHA256SUMS.txt`](SHA256SUMS.txt) | 备份文件的 SHA-256 校验和 |

## 注意

1. `current/` 是**原样归档**，不是经过修复和完整验证的新版本。请阅读 [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md)。
2. 安装应答文件含 `WillWipeDisk=true`，会**删除 Disk 0 全部分区和数据**，不应在存有重要数据的硬盘上直接试用。
3. 归档不包含微软 Windows 7 / Windows AIK 原始 ISO、商业软件、产品密钥或驱动二进制文件；使用时需自行提供合法来源的文件。
4. 私密 GitHub 仓库仍不应存放密码、产品密钥或账号凭据。
5. Windows 7 已结束支持，项目更适合隔离或受控环境中的怀旧影音主机。

## 制作流程（待测试）

先在准备电脑上安装 AIK、将 AIK 原始文件提取到文件夹并运行 `current/Build/00_Prepare_Files_For_UltraISO.cmd`；在 UltraISO 中打开 Windows 7 原版 ISO，按 `current/Docs/README_ZH.txt` 合并文件。刻录前**检查 EFI 光盘启动入口、容量和 OEM 目录合并结果**。在测试系统中先验证自动审计，再验证恢复镜像能否实际恢复到 OOBE。

详细资料见 [`current/Docs/README_ZH.txt`](current/Docs/README_ZH.txt) 和 [`docs/KNOWN_ISSUES.md`](docs/KNOWN_ISSUES.md)。
