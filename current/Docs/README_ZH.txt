Windows 7 专业版 SP1 x64 | UltraISO 合盘方案（修正版）
===================================================

重点修正：本方案不使用 oscdimg 制作 ISO。你直接使用 UltraISO 打开原版 Windows 7 ISO，加入文件后“另存为”新 ISO，再用 UltraISO 刻录 DVD DL。

一、AIK 与 WinRE 的分工
Windows 7 自带 Winre.wim，一般在首次 OOBE 前的 C:\Windows\System32\Recovery\Winre.wim。
Windows AIK 用于制作捕获专用 WinPE、提供 ImageX 等部署工具；它不是 Windows 7 原版 WinRE 的来源。
目标电脑无需安装整个 AIK。制作电脑安装一次 AIK 用来生成 CapturePE.wim 即可。
你要求的 AIK 完整目录仍会放在光盘的 AIK 子目录（是解包后的真实文件，不是 AIK.iso），但就系统恢复而言这部分是可选归档。

二、UltraISO 制盘
1. 在制作电脑上安装 Windows 7 AIK，另将 AIK 光盘的全部真实文件解压到 C:\Win7AIKSource，确保存在 StartCD.exe。
2. 运行 Build\00_Prepare_Files_For_UltraISO.cmd，脚本只生成 C:\Win7UltraISO_Additions，不生成 ISO。
3. 打开 UltraISO，菜单“文件 -> 打开”，选择原版可 UEFI 启动的 Windows 7 Professional SP1 x64 ISO。
4. 把 C:\Win7UltraISO_Additions 里面的内容添加到当前打开的 ISO 对应位置：
   Autounattend.xml              -> 光盘根目录
   AIK\                         -> 光盘根目录 AIK\（存放完整 AIK 原始文件）
   sources\$OEM$\...             -> 合并到原版 sources\$OEM$\...，不可替换原版 sources 文件夹
   README_Factory.txt            -> 光盘根目录
5. 菜单“文件 -> 另存为”，保存为新的 ISO。不要新建空白数据 ISO，也不要覆盖原版 ISO。
6. 检查新 ISO 的 EFI 启动信息是否仍保留，以及容量是否小于当前 DVD DL 的实际可刻录容量。最好用虚拟机先验证 UEFI 光盘启动。
7. 在 UltraISO 通过“工具 -> 刻录光盘映像”刻录新 ISO。

三、安装与恢复流程
- 仍然是磁盘 0 全盘清除后 GPT 自动分区，EFI 100 MiB、MSR 128 MiB、Windows 剩余空间，原生 1 MiB 对齐。
- 安装后自动进入审计模式，尝试自动收缩系统分区 32 GiB 并建立末尾 Recovery，部署 WinRE 和捕获专用 WinPE。
- 审计桌面生成“驱动安装完成后继续.cmd”，你只需手动安装驱动，需要时重启，全部安装完后运行该文件。
- 此后尝试 Sysprep /oobe -> 一次性 WinPE 离线捕获 -> 隐藏 Recovery -> 重新启动 OOBE。
- 自动捕获流程来自上一版，尚未经过 Windows 7 UEFI 实机测试。不可把脚本静态检查当作部署成功。

危险：Autounattend.xml 中 WillWipeDisk=true，会清除磁盘 0 的所有数据。必须先在测试盘/虚拟机验证，尤其是恢复入口是否真正能够从定制 install.wim 重装。

详细英文步骤见 Docs/README_EN.txt。
