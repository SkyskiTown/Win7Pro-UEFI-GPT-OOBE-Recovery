# Windows 7 Professional SP1 x64 · UEFI/GPT 审计模式与 OOBE 恢复

本仓库保存 Windows 7 Professional SP1 x64 的 **UltraISO DVD DL 合盘、自动安装、审计模式驱动安装、WinPE 离线镜像捕获、WinRE 恢复配置** 脚本。微软原版 Windows 7 和 AIK 镜像、驱动及激活信息不在仓库中。

**重要：当前属于已修复源码问题但尚未实机认证的版本。** 自动安装会无提示清空磁盘 0。必须事先制作外部整盘备份，不能仅依赖隐藏恢复分区。

## 部署目标

- 唯一内部硬盘 Disk 0，UEFI/GPT，Windows 7 Professional SP1 x64。
- ESP 100 MiB、MSR 128 MiB、Windows 剩余空间；审计时收缩 32 GiB，在末尾建立 Recovery。系统原生 1 MiB 对齐。
- 安装后自动进入 Audit Mode；手动安装驱动后，运行桌面“驱动安装完成后继续.cmd”。
- 自动封装到 OOBE，临时 WinPE 从内部分区离线捕获 install.wim，完成后将 Recovery 隐藏。
- WinRE 由 Windows 7 提供；Windows AIK 用于制作 WinPE / ImageX。**UltraISO** 是唯一用来编辑、保存及刻录合盘 ISO 的软件；AIK 的真实文件位于 ISO 内 AIK 目录，而不是嵌套 ISO。

## 使用文件

| 路径 | 用途 |
| --- | --- |
| [current/Build/00_Prepare_Files_For_UltraISO.cmd](current/Build/00_Prepare_Files_For_UltraISO.cmd) | 在制作电脑准备 UltraISO 合盘目录 |
| [current/Build/01_Verify_Staging_For_UltraISO.cmd](current/Build/01_Verify_Staging_For_UltraISO.cmd) | 制作目录完整性检查 |
| [current/Docs/README_ZH.txt](current/Docs/README_ZH.txt) | 完整中文版操作流程 |
| [current/Docs/README_EN.txt](current/Docs/README_EN.txt) | English instructions |
| [current/Payload/](current/Payload/) | 无人值守 XML、Audit、Sysprep、ImageX / WinPE 脚本 |
| [tests/test_static.py](tests/test_static.py) | 不依赖 Windows 的源码静态测试 |
| [docs/KNOWN_ISSUES.md](docs/KNOWN_ISSUES.md) | 已修复项及仍须实机验证的项目 |
| [docs/FIX_LOG_2026-11-27.md](docs/FIX_LOG_2026-11-27.md) | 本次修改摘要 |
| [archive/deployment-packages/](archive/deployment-packages/) | 之前所有部署 ZIP 的原始备份 |
| [archive/Windows-8.1-registry/](archive/Windows-8.1-registry/) | Windows 8.1 注册表历史备份 |

## 状态与验证

静态检查检查了 XML 结构、标记文件、审计阶段执行顺序、BCD 独立 RAMDisk 选项、捕获和隐藏分区的顺序。**静态测试不能证明 WinPE 能在目标机器启动、ImageX 能成功捕获、或 F8 恢复能还原到 OOBE。**

尤其要完成 [测试检查清单](docs/TEST_CHECKLIST.md) 中的 Win7 UEFI 安装、审计重启、离线捕获、F8 系统恢复及外部整盘恢复测试。WinPE 3.0 的 ImageX 存在微软记录过的兼容故障，不能跳过实测。

## 校验信息

`SHA256SUMS.txt` 只包含未更动的 `archive/` 历史备份文件 SHA-256；当前源码随 Git 提交更新，原来的旧校验值已移除，避免错误提示。

Windows 7 已停止安全支持，建议在可信或隔离的局域网环境中使用，勿公开暴露管理服务。
