# DeckTerm

在 iPhone、iPad 和 Android 设备上，通过 SSH 进入自己工作站的 Agent Deck。手机优先显示会话列表，平板宽屏保留预览。支持触控选取、中文输入、粘贴前预览和 SSH 跳板。

**[打开安装指南](https://vmax-lab.github.io/DeckTerm/)** · [文字版步骤](docs/INSTALL.md) · [全部版本](https://github.com/Vmax-lab/DeckTerm/releases) · [反馈问题](https://github.com/Vmax-lab/DeckTerm/issues)

## 下载 1.3

| 设备 | 安装包 | 安装方式 |
| --- | --- | --- |
| iPhone 和 iPad，系统版本 17 或以上 | [下载 IPA](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-iOS.ipa) | 保存到「文件」，在 SideStore 的 My Apps 点「＋」导入 |
| Android 手机和平板，8.0 或以上 | [下载 APK](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-Android.apk) | 下载后，用文件管理器打开已签名的 APK |

首次设置 SideStore 需要用自己的电脑。免费 Apple 账户的签名有效期为 7 天，建议每 5 天在设备上刷新 SideStore 和 DeckTerm。若商店找不到 LocalDevVPN，请先查看[安装工具和备用方案](docs/INSTALL.md)。

[校验文件](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/SHA256SUMS.txt) · [离线安装包和指南](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-offline.zip)

## 第一次使用

1. 确认自己的工作站已启用 SSH，登录的账号可以运行 `agent-deck`。打开「添加主机」，填写地址、用户名和端口。
2. 同一网络或已接入 Tailscale 时可选「直连」。通过已获授权的服务器中转时选「SSH 跳板」。「自动」只在直连网络不可达时尝试跳板。
3. 在「本机公钥」复制公钥，交给管理员为相应账号授权。每台设备有独立密钥，使用跳板还需授权跳板账号。
4. 点「保存并连接」，通过可信渠道核对完整主机指纹。需要自动连接时，在主机旁的「…」中选「启动时连接此主机」。

安装包不含预设主机或账号。不要在 GitHub 上提交真实连接配置、私钥、配对文件或验证码。

## 构建和验证

| 工程 | 构建 | 验证 |
| --- | --- | --- |
| [Apple](apple/) | 在 Mac 上用 Xcode 打开 `apple/DeckTerm.xcodeproj`，选择自己的 Team | 在 `apple/` 运行 `swift test` 和[本机 SSH 回环测试](apple/README.md#构建和验证) |
| [Android](android/) | 设置 JDK 17、Android SDK 35 后在 `android/` 运行 `bash build.sh` | 按[测试说明](android/README.md#构建和测试)安装测试依赖后运行 `bash tests/check.sh` |

## 维护和许可

由 [Vmax-lab](https://github.com/Vmax-lab) 维护。欢迎通过 [Issues](https://github.com/Vmax-lab/DeckTerm/issues) 反馈，附上设备型号、系统版本、DeckTerm 版本和可复现步骤。截图请先遮盖个人信息和终端输出。

Apple 工程与安装指南使用 [MIT](apple/LICENSE)。Android 工程使用 [GPL-3.0-only](android/LICENSE)。第三方组件保留原许可，详见[许可范围](LICENSE)。
