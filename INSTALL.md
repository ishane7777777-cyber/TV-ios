# LibreTV iOS 客户端（原生 SwiftUI）

原生 SwiftUI 影视聚合客户端，默认接入 `https://tv.19lab.top` 聚合接口，
支持用户自行添加 AppleCMS 数据源。v1 包含：首页、发现、搜索、详情、播放、我的。

## 功能特点

- 100% 原生 SwiftUI，无 WKWebView
- 首页 / 发现：豆瓣热门片单，点按后自动跨源搜索
- 搜索：并行查询所有已启用的数据源，同名结果自动合并
- 详情：多线路切换、选集、收藏、简介与演职人员
- 播放：内置 AVPlayer 播放 HLS，自动记录观看进度
- 数据源：内置 9 个源，可开关、编辑、删除、添加自定义源
- 设置：成人内容过滤、清空历史、恢复默认源
- 收藏 / 历史 / 数据源均保存在本机 UserDefaults

> v1 暂未接入直播频道。

## 目录结构

```
LibreTV/
├─ LibreTVApp.swift        入口
├─ ContentView.swift       四栏 Tab 根视图
├─ Theme.swift             配色与外观
├─ Models.swift            数据模型
├─ APIClient.swift         聚合接口客户端
├─ AppStore.swift          状态与本地持久化
├─ Components.swift        通用组件
├─ HomeView.swift          首页
├─ DiscoverView.swift      发现
├─ SearchView.swift        搜索 / 标题搜索
├─ DetailView.swift        详情
├─ PlayerView.swift        播放器
├─ ProfileView.swift       我的
└─ SourceManagerView.swift 数据源管理
```

## 装机步骤（自签名，免费 Apple ID 即可）

### 1. 安装 Xcode

从 **App Store** 安装 **Xcode**（约 12–15GB），打开一次完成额外组件安装，然后：

```bash
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
```

### 2. 生成 / 更新工程

工程由 XcodeGen 描述，源码文件变更后建议重新生成：

```bash
# 未安装时：brew install xcodegen
xcodegen generate
```

本次已同步更新 `LibreTV.xcodeproj`，不重新生成也可以直接打开编译。

### 3. 打开工程并配置签名

```bash
open LibreTV.xcodeproj
```

1. 选中 **LibreTV** target
2. **Signing & Capabilities** → 勾选 **Automatically manage signing**
3. **Team** 选择你的 Apple ID（免费 Personal Team 即可）
4. 若 `top.lab19.tv.ios` 被占用，改成唯一的 Bundle Identifier

### 4. 连接 iPhone 运行

1. 数据线连接 iPhone，手机上点「信任此电脑」
2. Xcode 顶部选择你的 iPhone
3. 点 **▶ Run**（Cmd+R）

### 5. 信任开发者证书

iPhone **设置 → 通用 → VPN 与设备管理** → 选中你的 Apple ID 描述文件 → **信任**。

### 6. 免费证书续期

免费证书 7 天有效，过期后连回 Mac 再 Run 一次即可，本机数据不丢。

## 数据源说明

- 默认数据源写在 `SourceConfig.bundled`（Models.swift），首次安装自动写入。
- 搜索与详情统一请求聚合接口，数据源列表由 App 本地维护。
- 自定义源需为标准 AppleCMS `api.php/provide/vod` 接口。
- 入口：我的 → 数据源管理。

## 常见问题

- **编译报签名错误 / No accounts**：未登录 Apple ID，见步骤 3。
- **提示未受信任**：见步骤 5。
- **搜索很慢或部分无结果**：不同源站响应速度差异较大，可关闭慢源后重试。
- **详情页没有播放地址**：该源未收录，切换到其他线路即可。
- **播放黑屏**：多数是源站 m3u8 失效，换线路或换片源。
