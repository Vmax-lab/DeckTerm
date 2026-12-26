# DeckTerm 1.3 安装指南

[下载 iOS / iPadOS 版](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-iOS.ipa) · [下载 Android 版](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-Android.apk) · [离线安装包和指南](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-offline.zip)

只解压离线 ZIP。请保留 IPA 和 APK 原样。  

## iPhone / iPad · iOS 或 iPadOS 17 及以上
使用 DeckTerm-1.3-iOS.ipa，两种设备共用。直接点开 IPA 或点「信任」不能完成安装。  
已设置好 SideStore 的同学直接看第 5 步。每台设备首次设置需要连接一次自己的电脑，正常续签在设备上完成。  

### 1. 准备安装工具
手机或平板设置锁屏密码，连 Wi-Fi。安装 LocalDevVPN，点 Connect，确认添加 VPN 配置。  
[LocalDevVPN 商店链接](https://apps.apple.com/app/localdevvpn/id6755608044)
若所在商店没有该应用，先看后面的「找不到 LocalDevVPN」。已有可用的 SideStore 本地 VPN 就沿用。  
电脑安装 iloader。Windows 请先按准备说明安装 iTunes。  
<https://iloader.app/>  
<https://docs.sidestore.io/docs/installation/prerequisites.html>  

### 2. 用自己的电脑安装 SideStore
用 USB 数据线连接并解锁设备，确认信任这台电脑。打开 iloader，用自己的 Apple 账户登录，选中自己的设备，点「Install SideStore (Stable)」，等图标出现。  
iloader 和 SideStore 均为第三方工具。请勿把密码、验证码、证书或配对文件发给他人。遇到撤销签名证书提示，先确认对其他开发应用的影响。  

### 3. 在设备上启用开发者模式
设置 → 通用 → VPN 与设备管理 → 开发者 App，选自己的账户。iOS 17 点「信任」，18 及以上按提示「允许并重新启动」。  
设置 → 隐私与安全性 → 开发者模式，开启并按提示重启，解锁后再次确认。  

### 4. 首先刷新 SideStore 本身
保持 Wi-Fi 连接，重新打开本地 VPN，进入 SideStore，用与 iloader 相同的账户登录。打开 My Apps，点 SideStore 右侧的剩余天数（如 7 DAYS），等刷新完成再导入 DeckTerm。  

### 5. 导入 DeckTerm
在聊天软件中用「分享 → 存储到文件」保存 DeckTerm-1.3-iOS.ipa。若从 Safari 下载，到「文件 → 浏览 → 下载项」找它。收到 ZIP 则先解压外层 ZIP。  
连 Wi-Fi，启用第 1 步的本地 VPN。打开 SideStore → My Apps → ＋，选中这份 IPA，按提示等待安装。看到 DeckTerm 和剩余天数后，从主屏幕启动。  
装好可断开本地 VPN。若平常通过 Tailscale 连接工作站，请切回 Tailscale。  

## 续签
免费签名有效期 7 天，建议每 5 天提醒一次。每台设备分别连接 Wi-Fi 和本地 VPN，在 SideStore → My Apps 点 Refresh All。确认 SideStore 和 DeckTerm 都恢复到 7 天。无需重下 IPA，后台刷新可能失败。  
过期先别删除 DeckTerm。若 SideStore 能打开，先试 Refresh All，必要时用同一账户重新导入 IPA。SideStore 也过期时，用原账户和电脑上的 iloader 重装 SideStore，按第 3、4 步恢复。重装不保证保留配置，公钥变化时需要重新授权。  
免费个人签名每台设备同时最多装 3 个应用，SideStore 和 DeckTerm 各占 1 个。若配对失效，可能需再次接电脑。  
<https://developer.apple.com/cn/help/account/basics/about-your-developer-account/>  
<https://docs.sidestore.io/docs/installation/install.html>  
<https://docs.sidestore.io/docs/troubleshooting/common-issues.html>  

## 找不到 LocalDevVPN
先看第 1 步官方准备说明。如果商店能安装 WireGuard，且完成第 2、3 步后，SideStore → Settings → User Customizations 下有「Export WireGuard Config」和「EMProxy (WireGuard) Server」，可尝试社区备用方案。  
从本机导出 SideStore.conf，启用上面的 EMProxy 开关。切换到 WireGuard，点「＋」，从文件导入刚导出的配置并启用。重新打开 SideStore，回到第 4 步，后续本地 VPN 指这条连接。若没有这些选项，先等官方适配。不要导入陌生人提供的配置。  
<https://apps.apple.com/app/wireguard/id1441195209>  
<https://github.com/SideStore/SideStore/issues/1838>  

## Android 手机 / 平板 · Android 8.0 及以上
用文件管理器打开 DeckTerm-1.3-Android.apk，核对来源后按系统提示安装。若需授权，只给当前可信文件来源授权，完成后可关闭。请遵守设备管理策略。无需电脑或定期续签。  
<https://support.google.com/android/answer/9457058?hl=zh-Hans>  

## 第一次连接自己的工作站
打开「添加主机」，输入自己的 SSH 地址、用户名和端口（默认 22）。目标账号需要能运行 agent-deck。  
局域网或 Tailscale 可达时用「直连」。通过中转服务器时选「SSH 跳板」，填写获准使用的跳板信息。「自动」在直连网络不可达时尝试跳板。  
点「本机公钥」，只把公钥交给管理员授权。各设备分别授权。使用跳板时也需为跳板账号授权。  
点「保存并连接」。首次连接请向管理员核对目标和跳板的完整 SHA-256 主机指纹，匹配后再信任。  
安装包没有内置个人主机和账号。[配置示例](../apple/Examples/)仅供参考。[下载 SHA-256 校验值](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/SHA256SUMS.txt)。  
