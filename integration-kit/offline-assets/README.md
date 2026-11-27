# 私有离线安装资源（不会提交到 GitHub）

在**制作光盘的电脑**上，将这些文件放在本目录：

- `python-3.8.10-amd64.exe`：从 python.org 获取的 Windows 7 兼容 Python 3.8.10 x64 完整安装程序。
- `ffmpeg.exe` 与 `ffprobe.exe`：同一版本、可在 Windows 7 x64 上执行的可信 FFmpeg 构建（7.0.1 Essentials 候选，须实测）。
- `Windows6.1-KB3063858-x64.msu`（可选）：Windows 7 对 Python 3.8 的加载器更新；如需使用，必须从微软官方渠道自行获取并核验。
- `config.json`：你自己的 HDHRProxy 真实设置，包括 M3U 订阅 URL；**不要上传 GitHub**。
- 如果 `config.json` 使用 `"m3u_file": "playlists/channels.m3u"` 而非订阅 URL，还需提供 `channels.m3u`。

这些文件在制作 DVD 时离线打包并通过 Windows Setup 自动复制到安装电脑。为避免泄露私人 IPTV 订阅信息，`.gitignore` 会排除本目录中除 README 外的所有文件。

注意：请使用已修订的 Python 3.8 兼容性分支。Windows 7 中由统一任务启动代理并在代理就绪、EPG 状态获得批准后才触发 EPG。此前未审批的 EPG 数据不会被默认视为已批准；这仍需要首次真实 MCE 扫描及导入验收。