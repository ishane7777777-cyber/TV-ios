# LibreTV iOS 客户端

把 `https://tv.19lab.top` 包装成一个原生 iOS App，用 WKWebView 全屏加载，
支持视频内联播放、自动播放、横竖屏切换，自签名后装到自己的 iPhone。

## 功能特点

- 全屏加载 `tv.19lab.top`，无 Safari 地址栏，体验接近原生
- 视频内联播放（不被 iOS 强制全屏）、直播流自动播放、支持 AirPlay / 画中画
- 已禁用页面缩放和橡皮筋滚动，竖屏横屏均适配
- 已配置 `NSAppTransportSecurity` 允许 http 直播源
- 后台保活音频（切到后台直播声音不中断）
- App 图标取自网站图标，已处理为无透明通道（App Store 合规）

## 装机步骤（自签名，免费 Apple ID 即可）

### 1. 安装 Xcode

从 **App Store** 搜索安装 **Xcode**（约 12–15GB）。
装完打开一次 Xcode，让它完成额外组件安装。

然后切换命令行工具路径（终端执行一次）：

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

### 2. 验证工程能编译（已在本机验证通过，可跳过）

```bash
cd LibreTV-iOS
./script/build_ios.sh sim
```

本项目已在 Xcode 27.2 / iOS 27.2 SDK 下通过模拟器构建，并在 iPhone 18 Pro 模拟器中实测：
首页正常渲染、影片海报加载、点击可进入播放页。

### 3. 打开工程并配置签名

```bash
open LibreTV.xcodeproj
```

在 Xcode 里：

1. 左侧选中 **LibreTV** 项目（蓝色图标）→ 中间选 **LibreTV** target
2. 顶部标签选 **Signing & Capabilities**
3. 勾选 **Automatically manage signing**
4. **Team** 下拉框选你的 Apple ID
   - 如果列表里没有，点下拉里的 **Add an Account…**，用你的 Apple ID 登录
   - 免费账号（Personal Team）也可以，无需付费
5. 如果 **Bundle Identifier** `top.lab19.tv.ios` 提示被占用，改成一个唯一的，
   例如 `top.lab19.tv.ios.你的名字`

### 4. 连接 iPhone 并运行

1. 用数据线把 iPhone 连到 Mac，手机上点「信任此电脑」
2. Xcode 顶部设备栏选中你的 iPhone（不是模拟器）
3. 点左上角的 **▶ Run**（或按 `Cmd+R`）
4. 第一次会在手机上安装 App，等待编译完成

### 5. 在手机上信任开发者证书

装好后点开 App 会提示「不受信任的开发者」：

1. iPhone **设置 → 通用 → VPN 与设备管理**
2. 找到你的 Apple ID 对应的描述文件，点 **信任**
3. 回到桌面打开 LibreTV 即可

### 6. 免费证书续期

免费 Apple ID 的签名有效期是 **7 天**。过期后 App 会闪退，
只需把手机连回 Mac，在 Xcode 里再点一次 **▶ Run** 重新签名安装即可，
数据不会丢。

## 想改加载的网址？

编辑 [LibreTV/ContentView.swift](LibreTV/ContentView.swift) 里的 `url` 常量，
重新 Run 即可。

## 想换图标？

替换 `LibreTV/Assets.xcassets/AppIcon.appiconset/icon-1024.png`
（必须是 1024×1024、无透明通道的 PNG），然后重新构建。

## 常见问题

- **"xcode-select: error: tool 'xcodebuild' requires Xcode"**
  → 只装了命令行工具没装 Xcode，请先装完整 Xcode（见步骤 1）。
- **Run 时提示签名失败 / "No accounts"**
  → 没在 Xcode 登录 Apple ID，Signing & Capabilities 里 Add an Account。
- **手机上点不开，提示未受信任** → 见步骤 5。
- **7 天后闪退** → 免费证书过期，连电脑重新 Run 一次。
- **打开后全黑屏**
  → 先看屏幕中央有没有「正在加载…」转圈：
  - 有转圈：说明 App 正常，只是站点首次加载慢（约 20–30 秒，海外服务器），耐心等；超过 30 秒会弹出错误码和「重试」按钮。
  - 完全没有转圈，且画面一闪就退回桌面：App 启动即崩溃，请用 Xcode 的 `Window → Devices and Simulators → 选中手机 → Open Console` 看崩溃日志。
- **加载失败了怎么看原因**
  → 错误页会直接显示 `NSURLError` 错误码，
  `-1009` 是手机没网/被墙，`-1202` 是证书不受信任，`-1001` 是超时。

