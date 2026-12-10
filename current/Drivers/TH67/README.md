# TH67+ Ver. 6.1 / Windows 7 SP1 x64 全驱动审核模式部署

本配置仅用于实体 BIOSTAR TH67+ PCB Ver. 6.1。禁止用于其他 PCB 版本或操作系统。原厂支持：https://www.biostar-usa.com/app/en-us/eol/introduction.php?S_ID=528

## 状态与准备
自动化框架已接入，原厂安装包及其静默参数尚未取得、核实或实机验收。不能将空模板当成可运行的完整驱动包。必须先在实机确认 PCB 印字 Ver. 6.1（SMBIOS 可能不报告版本），准备完整原厂 Win7 x64 安装包，保留 CAB、INF、MSI、控制面板等依赖，不仅提取 INF。所有适用类别都执行，不根据已安装驱动版本跳过。不存在的设备不强制绑定；RST 必须核对实际 SATA 控制器、工作模式、硬件 ID。禁止 BIOS、ME 固件升级及改变 SATA 模式。

## 简体中文 AIK
完整包 KB3AIK_CN.iso：https://www.microsoft.com/zh-cn/download/details.aspx?id=5753
SP1 补充包 waik_supplement_zh-cn.iso：https://www.microsoft.com/zh-cn/download/details.aspx?id=5188
两者必须为简体中文，不能混用英文版。先装完整包，再按主 README 应用补充包，确认 PE 3.1 x64（6.1.7601）。脚本使用 DISM /English 仅为了稳定解析输出，并不改变工具或映像语言。现有检查验证 PE 版本与架构，不自动证明 ISO 的语言或来源；请根据官方文件名和实际介质人工核对。

## 本地驱动目录
在制作电脑创建 C:\TH67DriverPack，按模板八个目录保存完整解压包，将 DriverManifest.template.csv 复制为 DriverManifest.csv。逐项审核：
- Installer：相对路径（如所属目录下的实际 EXE/MSI）；Arguments：从对应原厂安装包或实测取得的完整静默、禁止自动重启参数；MSI 不含 /i（脚本自动添加），须含 /qn 或 /quiet 及 /norestart 或 REBOOT=ReallySuppress。
- SHA256：实际入口文件 SHA256；Evidence：参数来源及版本，Reviewed=YES 仅在审查后填写。模板没有猜测参数。禁止填入固件刷写程序。
- HardwareIdRegex：实际设备硬件 ID 匹配规则；RST、核显、CIR 必填，其他类别可按实际硬件填写。空值表示无条件执行。RebootAfter=YES 表示该包明确要求重启。
- 每次先把完整原厂目录从 DVD 复制到 C:\FactoryAutomation\TH67DriverScratch 下的独立可写目录，核对入口哈希再安装，成功后清除本次临时包；失败则保留现场。仍须核实各厂商安装程序是否存在额外的重启后源文件依赖。入口哈希并非整个驱动包的签名验证。

## 构建和安装
执行 current/Build/04_Build_TH67_Full_Drivers.cmd（管理员）。它调用原清理重建流程，校验清单及入口哈希，将完整驱动目录放在 DVD 根 TH67Drivers（不把驱动安装包复制进恢复映像），并标记必需自动驱动模式。没有完整清单或包时停止构建；通用 03 入口仍保留手动驱动模式。检查 DVD DL 容量，按主教程合并 UltraISO，不改变分区布局。

进入审核模式后，原恢复分区准备完成即自动执行八类原厂完整安装程序。驱动安装退出 3010 或明确要求重启时，返回 Windows Setup 的 OnRequest=2，使同一命令重启后继续；不主动调用 shutdown，不重复执行成功类别。出现中断、未知退出码、设备错误或包变化时停止，保留日志，禁止封装。不要直接删除 .running 标记，先核查实际安装状态。日志在 C:\FactoryAutomation\Logs\TH67Drivers。所有安装成功且没有未处理设备错误后，人工验收控制面板、声音、网卡、USB、存储等完整功能，再运行原桌面“驱动安装完成后继续.cmd”封装。自动驱动成功不等于功能实机验收。该入口不会自动封装，防止未经确认捕获异常映像。

尚未在 TH67+ 实机验证，禁止将本配置视为已完成的全自动镜像。仓库不存储原厂驱动二进制或个人配置。
