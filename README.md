# DeckTerm

在 iPhone、iPad 和 Android 设备上，通过 SSH 进入自己工作站的 Agent Deck。手机优先显示会话列表，平板宽屏保留预览。支持触控选取、中文输入、粘贴前预览和 SSH 跳板。

**[打开安装指南](https://vmax-lab.github.io/DeckTerm/)** · [文字版步骤](docs/INSTALL.md) · [全部版本](https://github.com/Vmax-lab/DeckTerm/releases) · [反馈问题](https://github.com/Vmax-lab/DeckTerm/issues)

## 选择安装方式 · v1.3

| 设备 | 下载 | 如何安装和续签 |
| --- | --- | --- |
| iPhone / iPad，有 Mac | [Xcode 工程 ZIP](https://github.com/Vmax-lab/DeckTerm/archive/refs/tags/v1.3.zip) | [在 Mac 签名运行](https://vmax-lab.github.io/DeckTerm/#xcode)，无需 SideStore，续签时用原工程 |
| iPhone / iPad，希望在设备上续签 | [未签名 IPA](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-iOS.ipa) | [用电脑安装 SideStore 稳定版](https://vmax-lab.github.io/DeckTerm/#sidestore)，先成功刷新 SideStore，再导入 IPA |
| Android 手机和平板，8.0 或以上 | [已签名 APK](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-Android.apk) | [用文件管理器安装](https://vmax-lab.github.io/DeckTerm/#android-title)，无需定期续签 |

iOS / iPadOS 17 起支持。免费个人签名有效期为 7 天，建议第 5 天在每台设备上检查并续签。已有安装请沿用原签名方式。切换前请先[核对连接配置](https://vmax-lab.github.io/DeckTerm/#keep)。遇到服务器繁忙或超时，先看[登录故障处理](https://vmax-lab.github.io/DeckTerm/#signin)。

[校验文件](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/SHA256SUMS.txt) · [原版离线安装包](https://github.com/Vmax-lab/DeckTerm/releases/download/v1.3/DeckTerm-1.3-offline.zip)（安装说明以[在线指南](https://vmax-lab.github.io/DeckTerm/)为准）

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
