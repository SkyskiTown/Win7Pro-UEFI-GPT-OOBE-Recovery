Windows 7 + HDHRProxy 统一版本要求

目标: Windows 7 Professional SP1 x64, UEFI/GPT
MCE: Windows 7 内置 Media Center
PowerShell: 最低 2.0, 系统自带, 不安装 WMF 5.1
Python: 3.8.10 x64, C:\Program Files\Python38, 不需要 PATH
.NET Framework: 4.8, Release >= 528040
EPG123: 1.8.4.3 Client Only
FFmpeg / FFprobe: 7.0.1 Essentials x64 同一构建; Windows 7 实机候选版
HDHomeRun BDA: 具体设备对应的 Windows 7 x64 驱动
Word: 2013 SP1, 可选
Windows AIK: Windows 7 AIK / WinPE 3.0, 仅制盘电脑使用
UltraISO: 支持 UEFI 启动记录和 DVD DL, 仅制盘电脑使用

需要预先准备的离线资源:
python-3.8.10-amd64.exe
ndp48-x86-x64-allos-enu.exe
epg123Setup_v1.8.4.3.exe
ffmpeg.exe
ffprobe.exe
config.json
channels.m3u (只在使用本地频道列表时)
Windows6.1-KB3063858-x64.msu (可选)

首次进入审计模式后由部署脚本安装组件; 若需要 .NET 重启, 按脚本提示重启进入审计模式后重新运行 AuditStart.cmd。
HDHRProxy 安装于 C:\HDHRProxy, Python 安装于 C:\Program Files\Python38。
Windows 7 原生 Task Scheduler 2.0 运行同一 HDHRProxy/EPG 任务。
不安装多套软件版本, 不安装重复 EPG 定时服务, 不要求 PowerShell 5.1。

尚未完成 Windows 7 实机全流程测试, 不可标记 OK。
