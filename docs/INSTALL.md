# DeckTerm 1.3 安装指南

[打开分步安装页](https://vmax-lab.github.io/DeckTerm/) · [下载校验值](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/SHA256SUMS.txt) · [反馈问题](https://github.com/Vmax-lab/DeckTerm/issues)

| 你需要什么 | 文件 | 续签 |
| --- | --- | --- |
| 有 Mac，想减少对第三方服务的依赖 | [v1.3 源码 ZIP](https://github.com/Vmax-lab/DeckTerm/archive/refs/tags/v1.3.zip) | 用 Xcode 原工程续签 |
| 希望在 iPhone / iPad 上刷新签名 | [DeckTerm-1.3-iOS.ipa](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-iOS.ipa) | 首次用电脑安装 SideStore，之后可在设备上刷新 |
| Android 手机或平板 | [DeckTerm-1.3-Android.apk](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-Android.apk) | 无需定期续签 |

iPhone 和 iPad 需 iOS / iPadOS 17 或更高版本。两台设备共用同一份源码或 IPA，分别签名和授权公钥。[Apple 免费个人签名](https://developer.apple.com/support/compare-memberships/)有效期为 7 天，每台设备同时最多安装 3 个这类应用。建议第 5 天检查并续签。

本页提供个人签名安装步骤。当前没有 DeckTerm 的 App Store 下载或 TestFlight 邀请链接。

**已有 DeckTerm 的同学先别删 App。** 优先用原方式续签。准备切换安装方式时，请先看[保留连接配置](#保留连接配置)。

## 用 Mac 和 Xcode 安装

用自己的 Apple 账户签名，不依赖 SideStore、Anisette 或本地 VPN。需要在每次续签时用 Mac。

1. 在 Mac 上安装完整的 [Xcode](https://apps.apple.com/app/xcode/id497799835)，启动并安装 iOS 开发组件。[下载源码](https://github.com/Vmax-lab/DeckTerm/archive/refs/tags/v1.3.zip)，解压，双击 `DeckTerm-1.3/apple/DeckTerm.xcodeproj`，等依赖下载完成。保留这份工程。
2. 在 Xcode 的 Settings → Accounts（或 Apple Accounts）中登录自己的 Apple 账户。点左侧蓝色工程图标，在 Targets → DeckTerm → Signing & Capabilities 开启自动签名，Team 选择自己的 Personal Team。首次安装将 Bundle Identifier 改成唯一值，例如将 `org.yourname.DeckTerm` 的 `yourname` 换成个人英文代号。
3. 用数据线连接并解锁设备，信任自己的 Mac，在 Xcode 顶部选择真机，按 **⌘R**。若系统要求，配对后在「设置 → 隐私与安全性 → 开发者模式」开启开关并重启确认。提示开发者未受信任时，到「设置 → 通用 → VPN 与设备管理」仅信任自己的开发者账户。再回到 Xcode 运行。
4. 看到「添加主机」或原有主机列表后，停止 Xcode 调试，从主屏幕重新打开应用，确认可连接工作站。

**续签**　建议第 5 天解锁、连线，用同一工程、Team 和 Bundle Identifier 选择该设备，再按 **⌘R**。签名已配好时也可运行 `apple/安装或续签.command`。若脚本被系统拦截，直接使用 Xcode。检查构建成功且断开后能正常打开。

[Apple 真机运行说明](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices) · [项目构建说明](../apple/README.md#构建和验证)

## 用 SideStore 在设备上续签

首次安装使用自己的电脑。若 My Apps 中的 SideStore 已能手动刷新，可直接看第 5 步。建议使用**独立稳定版**。iloader 和 SideStore 都是第三方工具，不要向他人发送账号密码、验证码或配对文件。

1. **准备本地 VPN。** 设置设备锁屏密码，连接 Wi-Fi。已在用 LocalDevVPN 或 StosVPN 的，连接其中一个，跳过 WireGuard 和 EMProxy 步骤。首次设置请安装 [WireGuard](https://apps.apple.com/app/wireguard/id1441195209)，在 [SideStore 官方准备页](https://docs.sidestore.io/docs/installation/prerequisites.html) 找到 Preparing Your Devices，点第 2 项的 **here** 下载 `SideStore.conf`。在 WireGuard 点「＋ → 从文件或压缩包创建」，选中该文件，允许添加 VPN，开启 SideStore 隧道。只用官方配置。
2. **电脑安装 SideStore。** 下载 [iloader](https://iloader.app/)，Windows 先按官方准备页安装 iTunes。用数据线连接并解锁设备，确认信任自己的电脑。在 iloader 登录自己的 Apple 账户，选中设备，点 **Install SideStore (Stable)**。
3. **启用真机运行。** 在「设置 → 通用 → VPN 与设备管理」选择自己的开发者账户。iOS 17 点「信任」，18 及以上按提示允许并重启。进入「设置 → 隐私与安全性 → 开发者模式」，开启并按提示重启、确认。
4. **先手动刷新 SideStore 本身。** 确认 Wi-Fi 和本地 VPN 已连接。打开 SideStore，按提示允许本地网络访问。使用 WireGuard 时，在 Settings → User Customizations 开启 **EMProxy (WireGuard) Server**，点 Restart Now，再打开 SideStore。用与 iloader 相同的账户登录，在 My Apps 点 SideStore 右侧的剩余天数。应用可能返回主屏幕，稍后重开。确认刷新成功再继续。刚安装时显示 7 DAYS 不能证明已刷新。失败先看[登录与刷新故障](#登录与刷新故障)。
5. **导入并验证 DeckTerm。** 将 [IPA](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-iOS.ipa) 存到「文件」，不要解压它。在 SideStore → My Apps → ＋ 选中 IPA。确认列表中有 **SideStore 和 DeckTerm**，点 **Refresh All**，等两款应用都刷新成功，再打开 DeckTerm。如果列表里只有 SideStore，后续自动化不会替 DeckTerm 续签。

### 续签和自动化

- **每台设备分别检查。** 建议第 5 天连接 Wi-Fi 和本地 VPN，点 My Apps → Refresh All，确认没有失败提示，两项均恢复到约 7 天。若平时通过 Tailscale 连接工作站，刷新时切到本地 VPN，完成后再切回。
- **可选的每日自动化。** 先手动刷新成功。打开 Settings → Background Refresh。在系统「快捷指令 → 自动化」中选择「特定时间」，选每天通常连接 Wi-Fi 的时间，添加 SideStore 的 **Refresh All Apps** 操作，选择立即运行或启用自动化。若已有任务，确认本机开关即可。手动运行一次并回 My Apps 核对。定时执行也需要本地 VPN，设置好定时任务并不保证续签成功。

[SideStore 官方安装步骤](https://docs.sidestore.io/docs/installation/install.html) · [Apple 快捷指令自动化](https://support.apple.com/zh-cn/guide/shortcuts/apd690170742/ios)

## 登录与刷新故障

- **Server busy、503、-1001** 可能与 Anisette 登录服务繁忙或请求超时有关。停止反复提交密码。检查 Wi-Fi 和本地 VPN，稍后重试。持续超时可换可信 Wi-Fi 排查。服务不可用时，重装 DeckTerm 通常无助于登录。
- **配对失效** 时，连接原电脑并按 [SideStore 故障说明](https://docs.sidestore.io/docs/troubleshooting/common-issues.html) 修复配对。遇到撤销证书提示时，先确认是否会影响同一账户的其他应用和设备。
- **有 Mac 且原本用 Xcode 安装** 时，直接用原工程续签。**只有 Windows** 且 SideStore 无法登录时，可在自己的电脑上用 [iloader](https://iloader.app/) 连接设备、登录并用 IPA 安装功能选取原版 IPA。信任开发者和开启开发者模式的步骤同上。此方法也需要在线签名，可能遇到同样的服务故障。后续应于 7 天到期前用电脑重新签名。

## 保留连接配置

- 先别删除 DeckTerm。应用还能打开时，从「… → 连接设置」私下记好主机、用户名、端口、跳板和启动选项，保留原始配置文件并核对本机公钥。不要分享私钥、验证码或终端截图。
- 用原签名方式、原账户和相同的应用标识更新。SideStore 还能打开时先试 Refresh All。若已过期，用原账户从电脑重装 SideStore，验证能刷新后再导入相同 IPA。
- 改变签名团队或应用标识可能会出现第二个图标，配置和钥匙串不一定继承。新版本能正常连接且确认可续签以后，再决定是否移除旧版本。若公钥变化，请管理员重新授权。

## Android 手机 / 平板 · Android 8.0 及以上
用文件管理器打开 DeckTerm-1.3-Android.apk，核对来源后按系统提示安装。若需授权，只给当前可信文件来源授权，完成后可关闭。请遵守设备管理策略。无需电脑或定期续签。

<https://support.google.com/android/answer/9457058?hl=zh-Hans>

## 第一次连接自己的工作站
打开「添加主机」，输入自己的 SSH 地址、用户名和端口（默认 22）。目标账号需要能运行 agent-deck。

局域网或 Tailscale 可达时用「直连」。通过中转服务器时选「SSH 跳板」，填写获准使用的跳板信息。「自动」在直连网络不可达时尝试跳板。

点「本机公钥」，只把公钥交给管理员授权。各设备分别授权。使用跳板时也需为跳板账号授权。

点「保存并连接」。首次连接请向管理员核对目标和跳板的完整 SHA-256 主机指纹，匹配后再信任。

安装包没有内置个人主机和账号。[配置示例](../apple/Examples/)仅供参考。[下载 SHA-256 校验值](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/SHA256SUMS.txt)。
