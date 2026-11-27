# Windows 7 Professional SP1 x64 + HDHRProxy 一体化部署

**统一版本要求见 [VERSION_REQUIREMENTS.md](VERSION_REQUIREMENTS.md)。目标 Windows 7 的 PowerShell 最低版本为系统自带的 2.0；不必安装 WMF 5.1。** 其他固定部署组件为 Python 3.8.10 x64、.NET Framework 4.8、EPG123 1.8.4.3 Client Only、FFmpeg/FFprobe 7.0.1 Essentials x64 候选版。制作光盘电脑可以使用其自带的 Windows PowerShell 5.1，但这不是 Windows 7 目标机的依赖。

本项目将两个 GitHub 私密仓库整合为一个**独立的新私密仓库**，以 Windows 7 Professional SP1 x64 的 UEFI/GPT、UltraISO DVD DL 和 OOBE 恢复流程为主体，将 HDHRProxyWMC-IPTV-Enhanced 作为系统预置软件。

**整合后不使用 Git submodule。** 两个原项目的文件会直接复制至新仓库中，分别位于 `Windows7/` 与 `HDHRProxy/`。`HDHRProxy_SOURCE.txt` 锁定 HDHRProxy 唯一来源与提交，`SOURCES.lock` 记录上游 Git 提交，方便后续比较更新。两个原仓库不会被修改。项目不包含微软原版安装 ISO 或个人 IPTV 订阅配置。

> **状态：源码整合与离线自动安装脚本已准备，但尚未在 Windows 7 实机通过端到端验证。** **已在 GitHub Actions 的 Windows/Python 3.8 及 Linux/Python 3.8 环境运行完整回归测试**，可移植的 Python 3.9 API 与并发测试时序问题已在兼容分支修复。新版审计脚本自动安装核心代理及统一 EPG 运行代码，并注册 Windows 7 兼容的登录任务；但是 Windows 7 上的真实 MCE 扫描、EPG123/LoadMXF 导入、转码与 WinRE 恢复仍未实机验收。**尚不能标为 OK 或直接用于重要数据磁盘。**

## 一、创建新私密仓库

在**制作光盘的 Windows 电脑**上安装并登录 [Git for Windows](https://git-scm.com/download/win) 和 [GitHub CLI](https://cli.github.com/)，并确保已登录具有两份私密仓库读取权限的 `SkyskiTown` 账号。

运行本工具包中的 `Create-New-Private-Repo.cmd`。该脚本会自动：

1. 克隆 Windows 7 项目的 `main` 分支，以及 HDHRProxy 专用的 `compat/windows-7` 分支（使用 `HDHRProxy_SOURCE.txt` 固定的准确提交）到临时目录。
2. 将 Windows 7 项目完整复制为 `Windows7/`，将 HDHRProxy 项目完整复制为 `HDHRProxy/`。
3. 加入 `build/`、`integration/`、测试、中文说明和上游提交记录。
4. 创建 `SkyskiTown/Win7Pro-MCE-HDHRProxy-Factory` **私密**仓库并推送初始提交。
5. 再次核对新仓库的可见性为 `Private`，不修改任何旧仓库。

如果新仓库已经存在，脚本会拒绝覆盖。需要在 GitHub 账户上具有创建仓库权限，并完成 GitHub CLI 登录；当前 ChatGPT 的 GitHub 连接本身**不包含直接创建仓库的接口**。

## 二、项目布局

```text
Win7Pro-MCE-HDHRProxy-Factory/
├── Windows7/                 Windows 7 原项目（完整源码及历史资料）
├── HDHRProxy/                HDHRProxy 私密仓库完整源码
├── integration/              Windows 7 自动安装 HDHRProxy 核心脚本
├── build/                    准备 UltraISO 合盘目录
├── offline-assets/           私有离线资源（仅 README 提交 GitHub）
├── tests-integration/        集成静态检查
├── SOURCES.lock              两项目 Git 提交来源
└── README.md                 本简体中文部署说明
```

## 三、准备离线安装资源

从原版来源获取下列文件，放入新仓库工作目录的 `offline-assets/`：

| 文件 | 用途 | 是否提交 GitHub |
| --- | --- | --- |
| `python-3.8.10-amd64.exe` | Windows 7 可用的 Python 3.8.10 x64 安装程序 | 否 |
| `ndp48-x86-x64-allos-enu.exe` | .NET Framework 4.8 完整离线安装程序 | 否 |
| `epg123Setup_v1.8.4.3.exe` | EPG123 1.8.4.3 Client Only 安装程序（从官方 ZIP 提取） | 否 |
| `ffmpeg.exe` | 兼容 Windows 7 的 FFmpeg x64 编码/转码工具 | 否 |
| `ffprobe.exe` | 与 FFmpeg 同一构建版本的探测程序 | 否 |
| `config.json` | 私有 HDHRProxy 配置，必须包含有效 M3U URL 或本地列表 | 否 |
| `channels.m3u` | 仅当配置使用 `playlists/channels.m3u` 时提供 | 否 |

推荐从 Python.org 的 [Python 3.8.10 发布页](https://www.python.org/downloads/release/python-3810/)取得 Python。**FFmpeg 和 FFprobe 均固定为同一版 7.0.1 Essentials x64**，这是 Windows 7 **兼容候选**构建，不是已通过本项目实机验证的保证版本。下载后应核对来源和文件完整性。不要将已有的 Windows 11 专用 FFmpeg 直接当作 Windows 7 兼容版。

**隐私提醒：** `config.json` 内的 IPTV 订阅 URL 可能含访问凭据。源代码仓库通过 `.gitignore` 排除这些本地资源，但刻录后的 DVD 会包含真实配置。请妥善保管光盘，不向他人公开配置。

## 四、使用 UltraISO 制作 Windows 7 + AIK + HDHRProxy 安装 DVD

在制作电脑上安装 Windows 7 AIK，把 AIK 光盘**实际文件目录**解压到 `C:\Win7AIKSource`，确认 `StartCD.exe` 存在。准备好第三节所列离线资源后，运行：

```cmd
build\Prepare-UltraISO.cmd
```

脚本先调用 Windows 7 原项目的 `Windows7\current\Build\00_Prepare_Files_For_UltraISO.cmd`，制作用于捕获恢复镜像的 WinPE，再自动加入以下文件：

- 完整的 HDHRProxy 源码，安装时通过 `sources\$OEM$\$1\HDHRProxy\` 自动进入 **`C:\HDHRProxy`**。
- Python 3.8.10 的离线安装程序、FFmpeg 和 FFprobe，安装时自动复制到 `C:\FactoryAutomation\ThirdParty\`。
- Windows 7 审计阶段自动运行的 Windows 7 PowerShell 2.0 兼容 `Install-HDHRProxy-Win7.ps1`，包括统一 EPG 运行代码、校验和后台登录任务。
- 私有 `config.json` 和可选的本地频道列表。
- 审计初始化后的软件安装钩子，并在驱动安装后继续封装前检查软件安装完成标记。

随后使用 **UltraISO 直接打开原版可 UEFI 启动的 Windows 7 Professional SP1 x64 ISO**，将 `C:\Win7UltraISO_Additions` 中的所有内容合并到光盘根目录，**不能删除或替换原有 `sources` 目录**。保留原版 `install.wim` 与 UEFI El Torito 启动信息。检查最终 ISO 大小与 DVD DL 容量后，使用 UltraISO 保存新 ISO 并刻录。

**此方案不会生成 `AIK.iso` 嵌套文件，也不自动调用 oscdimg。** AIK 的原版文件仍放在独立 `AIK/` 文件夹中。

## 五、系统安装时如何自动部署 HDHRProxy

完整流程如下：

1. 从 DVD DL 以 UEFI 模式启动，Windows Setup 自动**清空 Disk 0** 并安装 Windows 7 Professional SP1 x64。
2. Windows 自动进入 **Audit Mode**，创建末尾 32 GiB Recovery 并准备 WinRE / WinPE。
3. 审计初始化结束后，先部署 .NET Framework 4.8、EPG123 1.8.4.3 Client Only，再自动安装 Python 3.8.10，复制并实测 FFmpeg / FFprobe 7.0.1，执行 HDHRProxy 核心代理与 EPG 代码的编译、导入、配置和工具可运行性检查。
4. 使用 Windows 7 自带的 Task Scheduler 2.0 注册 **管理员组登录时**的静默统一运行任务。VBS 启动器检查系统完成 OOBE 后才运行，**审计模式不启动代理**。
5. 你手动安装必要的硬件驱动（包含所需 SiliconDust HDHomeRun/BDA 驱动），完成后双击桌面的 `驱动安装完成后继续.cmd`。
6. 继续批处理核对 HDHRProxy 已安装标记，再执行 Sysprep、WinPE 离线捕获、隐藏 Recovery 并返回 OOBE。
7. 首次 OOBE 创建**管理员账户**并登录后，通过 Windows 7 任务计划调用 `pythonw.exe` 静默启动 `C:\HDHRProxy\unified_runtime.py`。统一进程先等待代理和频道列表就绪，只有满足原有 EPG 审批及更新条件时才运行 EPG。

| 类型 | 安装位置 |
| --- | --- |
| HDHRProxy 源码、配置及 FFmpeg | `C:\HDHRProxy` |
| Python 3.8.10 x64 | `C:\Program Files\Python38` |
| 安装日志与恢复部署工具 | `C:\FactoryAutomation\Logs` |
| 启动项 | Windows 7 Task Scheduler `TH67 HDHRProxy Unified Runtime`（管理员用户登录触发） |
| Windows 7 出厂映像 | 硬盘末尾隐藏的 Recovery 分区 |

如果 Python、FFmpeg、完整 Python 3.8 代码、任务计划或配置验证失败，安装器**不会写入安装完成标记**，后续继续批处理也会拒绝 Sysprep；不会把失败的系统静默封装成已安装完成的镜像。

## 六、功能边界与待验证项目

- **已设计为自动处理：** Windows 7 的软件预置、Python 和 FFmpeg 离线安装、完整 HDHRProxy + EPG 源码检查、管理员登录后的统一代理/EPG 后台调度、恢复镜像中保留已部署软件。
- **自动化的前置限制：** .NET Framework 若要求重启，将停止当前审计安装并提示重启回审计模式继续，防止错误封装。原有 EPG 自动导入必须经过频道与 EPG 状态审批（不可绕过）；BDA 驱动需要在驱动阶段安装，MCE 首次频道扫描依赖已识别的调谐器；若没有兼容的 EPG123 或 LoadMXF 环境，自动 EPG 导入会失败并记录日志，不可标记已验收。
- **仍需测试：** TH67+ 固件的 UEFI 光盘启动、Windows 7 PowerShell 2.0 与任务 XML 注册、FFmpeg 运行、MCE HDHomeRun 识别、真实直播、首次频道扫描、实际 EPG123/LoadMXF 导入、ImageX 捕获、WinRE 全流程还原以及 IPTV 配置在 OOBE 恢复后的行为。

本仓库并未包含微软 Windows 7 / AIK 原始二进制文件，也未附加私人 IPTV URL 或第三方 Python / FFmpeg 安装程序。应当通过正式渠道自行取得相应授权与离线资源。

**安装光盘会自动删除目标磁盘数据。首次正式部署前务必做好外部整盘备份，并先在虚拟机或可擦除的测试硬盘验证整套流程。**

## 七、上游仓库

- Windows 7 原项目：`SkyskiTown/Win7Pro-UEFI-GPT-OOBE-Recovery`。
- HDHRProxy 原项目：`SkyskiTown/HDHRProxyWMC-IPTV-Enhanced`，基于 `jns630/HDHRProxyWMC-IPTV-Vista-7`。
- 新仓库 `SOURCES.lock` 保存准确的源提交 SHA。

## 八、兼容性测试与当前限制

- HDHRProxy 的 `compat/windows-7` 兼容分支使用 Python 3.8 分别在 Linux 和 Windows 的 GitHub Actions 中跑过 163 项回归用例；其中一项 HTTP 并发测试存在独立于 Python 版本的异步清理时序问题，已改成有超时的等待，再次测试通过。
- `epg/mxf_names.py` 的 Python 3.9 `str.removeprefix()` 已改成 Python 3.8 支持的写法。Win7 频道单 PowerShell 脚本和旧 EPG 定时任务检查也已改成旧系统支持的接口。
- 不能把 Windows 2022 + Python 3.8 测试等同于真实 Windows 7 x64 + PowerShell 2.0 + Media Center 机器验收。
- 首次实际安装前需要验证 Win7 管理员组计划任务和 OOBE 启动闸门。`C:\HDHRProxy\.win7-unified-installed` 只表示文件、运行时与任务注册成功，不代表直播或 EPG 导入成功。
- 自动登录任务只匹配本机管理员组成员；如果 OOBE 创建标准账户，则不会自动启动。
- Microsoft Windows 7 与 AIK 原版文件及第三方离线依赖、私有 M3U 源均不包含在源码仓库里。
## 九、HDHRProxy 单一来源与分支同步规则

HDHRProxy 的**实际程序源码只从** [HDHRProxyWMC-IPTV-Enhanced](https://github.com/SkyskiTown/HDHRProxyWMC-IPTV-Enhanced) 取得。共同的 Python、EPG、频道单修复必须先同步原仓库的 `develop`，Windows 7 专用功能在 `compat/windows-7` 维护，Windows 7 安装包只通过此锁定提交导入，不单独维护另一套代理源码。原仓库的 `main` 只有在明确要求合并时才更新。

`HDHRProxy_SOURCE.txt` 固定 `compat/windows-7` 及其提交；创建整合仓库时核对真实 HEAD，镜像准备阶段再次核对 `SOURCES.lock`。只要原仓库的兼容分支有新代码，就必须同步修改锁定提交、重新运行 CI、再重建安装包。这样不会无声采用未验证的最新代码，也不会把旧代理错误地当成已同步。集成部署的审计模式和 Task Scheduler 启动包装属于 Windows 7 工厂安装逻辑，并非 HDHRProxy 的第二份核心实现。
