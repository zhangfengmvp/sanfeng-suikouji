# iPhone 真机安装与签名指南

本 App 不发布到 App Store，而是通过 Xcode 直接安装到自己的 iPhone。

## 方案选择

- 免费个人 Apple ID：成本 0 元，适合先做出来自己用。签名通常 7 天有效，需要定期重签或重装。
- 付费 Apple Developer Program：约 99 美元/年，可 Ad Hoc 安装到指定设备，有效期通常 1 年，适合长期稳定自用。

建议先用免费个人 Apple ID 完成开发和真机验证；如果确认长期使用且不想频繁续签，再升级付费账号。

## 准备工作

1. 一台 Mac，安装最新版 Xcode。
2. 一个 Apple ID，并开启双重认证。
3. 一台 iPhone，开启开发者模式。
4. 数据线，用于连接 Mac 和 iPhone。

## 首次安装步骤

1. 打开 Xcode → Settings → Accounts，点击“+”添加 Apple ID。
2. 打开项目：`ios/PersonalLedger/PersonalLedger.xcodeproj`。
3. 选择 App target → Signing & Capabilities。
4. 勾选 Automatically manage signing，Team 选择你的个人 Apple ID。
5. 修改 Bundle Identifier 为全局唯一值，例如 `com.yourname.personalledger`。
6. iPhone 开启开发者模式：
   - iOS 16+：设置 → 隐私与安全性 → 开发者模式 → 开启并重启。
7. 用数据线连接 iPhone，在 Xcode 设备列表中选择你的手机。
8. 点击 Run，Xcode 会编译并安装 App。
9. 首次安装后，在 iPhone 上信任开发者：
   - 设置 → 通用 → VPN 与设备管理 → 选择你的 Apple ID → 信任。

## 权限配置

项目 `Info.plist` 必须包含：

- `NSMicrophoneUsageDescription`：用于语音记账录音。
- `NSSpeechRecognitionUsageDescription`：用于系统语音识别。

首次使用时系统会弹窗授权，必须允许才能使用语音记账。

## 7 天续签

免费个人 Apple ID 安装的 App 通常 7 天后无法打开。处理方式：

1. 用数据线连接 iPhone 和 Mac。
2. 打开项目并再次点击 Run。
3. 如果提示证书失效，在 Signing & Capabilities 重新选择 Team。
4. 重新安装后，再次确认信任开发者。

## 目标设备与工程

当前工程面向 iPhone 13 / iOS 15.4.1 兼容，部署目标为 iOS 15.4。工程路径：

```text
ios/PersonalLedger/PersonalLedger.xcodeproj
```

首次打开后请在 `Config.xcconfig` 中把 `API_BASE_URL` 改为你的云端地址，并在 Xcode 的 Signing & Capabilities 中选择自己的 Team。

## 常见问题

- **无法选择设备**：检查数据线、信任电脑弹窗、开发者模式是否开启。
- **签名失败**：确认 Bundle Identifier 唯一，Apple ID 已登录 Xcode，且没有 Team 冲突。
- **App 打开立即退出**：检查是否信任开发者，或重新安装。
- **录音被拒绝**：检查 `Info.plist` 和系统设置中的麦克风权限。

## 付费账号 Ad Hoc 说明

升级付费账号后，可在 Apple Developer 后台创建 App ID 和 Device，生成 Ad Hoc 描述文件。Xcode 使用该描述文件打包后，App 可在指定设备运行约 1 年，中途通常不需要每周重签。具体步骤以 Apple Developer 后台当前界面为准。
