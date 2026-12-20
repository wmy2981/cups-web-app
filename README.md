# CUPS Web App

[![CI](https://github.com/wmy2981/cups-web-app/actions/workflows/ci.yml/badge.svg)](https://github.com/wmy2981/cups-web-app/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/wmy2981/cups-web-app?display_name=tag)](https://github.com/wmy2981/cups-web-app/releases)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)

基于 [hanxi/cups-web](https://github.com/hanxi/cups-web) API Token 与 [chen08209/prism_ui](https://github.com/chen08209/prism_ui) 构建的原生 Flutter 客户端。

## 功能特性

### 1. 完整覆盖 `hanxi/cups-web` API

- **多服务器与明文 HTTP 支持**：支持添加并切换多个 `http://`（局域网 / 内网穿透）和 `https://` 服务器，使用 `cw_...` API Token 鉴权（支持 `Authorization: Bearer` 与 `X-API-Key` 两种请求头）。
- **打印与排版**：
  - 支持单文件打印与多张照片合并排版打印（逐图旋转、每页拼图数、照片日期水印、反色、大图压缩）。
  - 支持纯文本直接转 PDF 打印、证件正反面拼版（A4/A5）与发票二合一拼版。
  - 完整打印参数：彩色/黑白、单面/双面长边/双面短边、份数、方向、PPD/IPP 驱动纸张与介质及打印质量、进纸盒、缩放模式（含 10–400% 自定义缩放）、页码范围、奇偶页与偶数页倒序手动双面、N-up 多页合一（排列方向与子页边框）、镜像翻转、文字水印、服务端上传预处理。
  - 自动处理 `422 MISSING_FONTS`，展示缺失字体列表并支持一键使用回退字体继续打印。
- **文档工具与预览**：
  - 服务端转 PDF（含 Ghostscript 规范化）、发票二合一与证件照拼版（`/api/compose`）、页数预估（`/api/estimate`）、PDF 逐页服务端渲染预览（`/api/preview-page`）。
  - 图片预览支持旋转并保存/分享/入队；PDF 预览支持移动端左右滑动切页。
- **预置、队列与历史**：
  - 打印预置增删改与套用、全局默认预置设置。
  - CUPS 活动任务实时查看与取消。
  - 打印记录浏览（管理员支持查看全员）、原件及渲染 PDF 下载/预览、一键重新打印。
- **定时打印与 Bing 壁纸**：
  - 支持单文件、照片队列循环及每日 Bing 壁纸定时打印，内置今日 Bing 壁纸预览，支持开关、立即执行与删除。
- **远程 SANE 扫描**：
  - 扫描仪发现与健康探测、动态设备参数、实时扫描进度与日志、取消任务、扫描历史查看与下载，支持一键送入打印候选队列实现远程复印。
- **管理员控制台**：
  - 服务端版本更新检查、用户管理、系统参数与配额配置、历史文件清理、USB/网络打印机自动探测与一键驱动配置、内置驱动安装/卸载、自定义 `.ppd`/`.deb` 驱动上传、自定义字体（`.ttf`/`.ttc`/`.otf`）管理、API 密钥查看。

### 2. 打印候选队列与原生桥能力

- **系统分享自动入队**：在相册、微信、文件管理器等任意应用中「分享」一个或多个文件（或文本），或通过「打开方式」发送到本 App，自动写入本地持久化打印候选队列，等待用户调整参数后打印。
- **原生系统桥**：
  - 系统多文件选择器（`ACTION_OPEN_DOCUMENT`）与系统相机拍照直入队列。
  - 原生保存到系统下载目录（Android `MediaStore`）、系统分享与外部应用打开（`FileProvider`）。
  - Android 12+ 系统壁纸动态取色（Monet）。
  - 桌面图标长按快捷方式（选择文件打印 / 拍照添加打印 / 远程扫描）。
  - 打印/扫描过程屏幕常亮、完成通知与原生触觉反馈。
  - Windows 桌面端支持拖拽文件到窗口直接加入打印队列。
  - 设置、打印、任务、扫描与管理页的选择项使用行内锚定下拉菜单，减少抽屉嵌套。

### 3. `prism_ui` 主题样式与原生矢量图标

- **默认主题**：无液态玻璃、动态取色开启、深浅色跟随系统、触觉反馈开启。
- **可配置项**：
  - 液态玻璃：关闭 / 标准 / 极清
  - 色彩模式：跟随系统 / 浅色 / 深色 + OLED 纯黑深色
  - 色彩风格：`Vivid`（鲜明）/ `Tinted`（浸润）/ `Soft`（柔和）/ `Monochrome`（单色）
  - 动态取色开关与自定义种子色板
- **矢量图标**：Android Adaptive Icon 原生矢量资源（前景/背景/Android 13+ 单色主题图标）、`assets/icon.svg` 矢量源及应用内自定义 `prism_ui` `Glyph` 图标。

## 下载与安装

前往 [Releases](https://github.com/wmy2981/cups-web-app/releases) 页面下载对应平台的安装包：

- **Android APK**：
  - `*-android-arm64-v8a.apk`：主流 64 位 Android 设备（推荐）
  - `*-android-armeabi-v7a.apk`：老旧 32 位 ARM 设备
  - `*-android-x86_64.apk`：x86_64 模拟器 / 平板设备
  - `*-android-universal.apk`：通用全架构安装包
- **Windows 安装版（Inno Setup）**：
  - `*-windows-x64-setup.exe`：Windows 64 位标准安装程序（支持安装、升级与卸载时可选保留数据）
  - `*-windows-arm64-setup.exe`：Windows ARM64 标准安装程序（支持安装、升级与卸载时可选保留数据）
- **Windows 便携版**：
  - `*-windows-x64-portable.zip`：Windows 64 位（x86_64）免安装便携包
  - `*-windows-arm64-portable.zip`：Windows ARM64 免安装便携包
- `SHA256SUMS.txt`：各产物 SHA-256 校验值

## 快速开始

1. 在 `cups-web` 网页端登录并在「API 密钥」页面创建一个 API Token（`cw_...`）。
2. 打开本 App，进入「设置」→「添加服务器」，填入服务器地址（如 `http://192.168.1.10:8080` 或 `https://print.example.com`）与 API Token，点击「测试连接」并保存。
3. 直接在「打印」页选择文件/拍照，或从系统任意应用分享文件到 **CUPS Web** 即可加入候选队列等待打印。

## 本地开发

环境要求：Flutter `>=3.47.0`（Dart `>=3.10.0`）、JDK 17、Android SDK（API 35/36）。

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```

## 文档

- [架构与原生桥说明](docs/ARCHITECTURE.md)
- [语义化版本与发版流程](docs/RELEASE.md)
- [变更日志](CHANGELOG.md)
- [AI 协作与工程规范](AGENTS.md)

## 许可证

本项目遵循 [GNU General Public License v3.0](LICENSE)（因依赖采用 GPL-3.0 的 `prism_ui`）。
