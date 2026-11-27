# Windows 7 + HDHRProxy 一体化部署：唯一依赖版本

**目标电脑：Windows 7 Professional SP1 x64（原生 MCE）。PowerShell 2.0（最低），系统自带即可，不要另装 WMF 5.1。**

| 软件 | 统一部署版本 | 来源与安装位置 |
| --- | --- | --- |
| Windows | Windows 7 Professional SP1 x64 | 原版 ISO，UEFI/GPT |
| MCE | Windows 7 内置版 | 系统自带 |
| PowerShell | **2.0 最低版本** | 系统自带，无须 WMF 5.1 |
| Python | **3.8.10 x64** | `C:\Program Files\Python38`，不修改 PATH |
| .NET Framework | **4.8** | 随 DVD 离线安装；Release 至少 528040 |
| EPG123 | **1.8.4.3 Client Only** | 随 DVD 离线安装，版本不符则停止 |
| FFmpeg / FFprobe | **7.0.1 Essentials x64，同一构建** | `C:\HDHRProxy`，候选构建，必须通过 Windows 7 上的实际 MPEG-TS 编码测试 |
| HDHomeRun BDA 驱动 | 符合具体设备的 Windows 7 x64 驱动 | 在审计模式手动安装 |
| Word | Word 2013 SP1 | 可选；一键查看与打印频道单用 |
| Windows AIK / UltraISO | Windows 7 AIK (WinPE 3.0) / 支持 UEFI DVD DL 的 UltraISO | **只在制作光盘电脑上使用** |

制作光盘的 Windows 10/11 电脑可使用系统自带的 Windows PowerShell 5.1，因为它的 `build/Prepare-UltraISO.ps1` 只在制作电脑上执行。**目标 Windows 7 不需要 PowerShell 5.1。**

## 所需离线文件（只准备这些）

在新整合仓库 `offline-assets/` 中放入：

- `python-3.8.10-amd64.exe`：Python 官方安装程序。
- `ndp48-x86-x64-allos-enu.exe`：微软 .NET Framework 4.8 离线安装程序。
- `epg123Setup_v1.8.4.3.exe`：从 EPG123 1.8.4.3 官方发布 ZIP 中提取的安装程序，按此文件名保存。
- `ffmpeg.exe`、`ffprobe.exe`：匹配的 FFmpeg 7.0.1 Essentials x64 候选构建。
- `config.json`：私人 IPTV 配置；不要上传 GitHub。
- `channels.m3u`：仅在 `config.json` 指向本地 `playlists/channels.m3u` 时提供。
- `Windows6.1-KB3063858-x64.msu`：可选的 Windows 7 加载器补丁；需要时从微软取得。

系统安装时，DVD 先预置完整 HDHRProxy 源码，进入审计模式后先准备恢复环境，再安装所需运行组件。发生 .NET 更新重启要求时会明确停止，提示重启进入审计模式并重跑 `AuditStart.cmd`；不会假装已经完成。驱动安装后使用桌面继续脚本，封装到 OOBE，之后统一后台代理/EPG 任务启动。

**注意：** 7.0.1 是目前锁定的兼容候选，不是实机确认兼容的版本。Windows 7 上的系统更新先决条件、Python/.NET/EPG123 离线安装、MCE/BDA 直播、EPG 导入和 WinPE 恢复均仍须实机验证。确认前不标记 OK。

Windows 7 和 Python 3.8 已停止安全维护，请在可信或隔离的网络中使用。
