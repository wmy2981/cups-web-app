# CUPS Web Flutter App

基于 [hanxi/cups-web](https://github.com/hanxi/cups-web) API Token 与 [chen08209/prism_ui](https://github.com/chen08209/prism_ui) 构建的原生 Flutter 客户端。

## 核心能力

1. **完整 cups-web API 支持**
   - **服务器与鉴权**：支持多服务器管理，允许添加 **HTTP**（局域网/内网穿透）与 **HTTPS** 服务器，支持 `Authorization: Bearer <token>` 与 `X-API-Key` 两种 API Token 认证方式。
   - **打印与排版**：单文件打印、多图合并排版打印（逐图旋转、每页拼图数、日期水印、反色、压缩大图）、完整打印参数（彩色/黑白、单面/双面长边/短边、份数、方向、PPD 驱动纸张/介质/质量、进纸盒、缩放含自定义百分比、页码范围、奇偶页/偶数倒序手动双面、N-up 多页合一与边框、镜像、文字水印、字体缺失 422 自动提示与回退、上传预处理）。
   - **文档工具**：服务端转 PDF（含 Ghostscript 规范化）、发票二合一与证件拼版（`/api/compose`）、页数预估（`/api/estimate`）、PDF 逐页服务端渲染预览（`/api/preview-page`）。
   - **预置、队列与记录**：打印预置增删改套用与全局默认预置、CUPS 实时活动任务列表与取消、历史打印记录（含管理员查看全员）、原件/渲染 PDF 下载与一键重新打印。
   - **定时打印与 Bing 壁纸**：定时任务列表/新建/开关/立即执行/删除，支持单文件、照片队列循环与每日 Bing 壁纸预览和定时打印。
   - **远程 SANE 扫描**：扫描仪发现与健康探测、动态设备选项、异步扫描任务进度与日志、取消扫描、历史下载以及一键加入打印候选队列（扫描即复印）。
   - **管理员控制台**：版本更新检查、用户增删、系统参数配置、历史清理、打印机自动探测与驱动一键配置/安装/卸载、PPD/DEB 驱动上传、自定义字体上传/删除/刷新、API 密钥查看。

2. **打印候选队列与原生桥**
   - **系统分享自动入队**：支持从系统相册、微信、文件管理器等应用分享单个或多个文件（含纯文本）及外部「打开方式」自动加入本地持久化打印候选队列，等待用户确认参数后打印。
   - **其它原生桥**：系统多文件选择器、相机拍照直入队列、保存到下载目录（MediaStore）、原生分享/外部打开、Android 12+ 动态壁纸取色（Monet）、桌面长按快捷方式（Shortcuts）、任务完成本地通知、打印/扫描过程屏幕常亮、原生触觉反馈。

3. **prism_ui 主题与图标**
   - 默认配置：**无液态玻璃**、**动态取色**、**深浅色跟随系统**、**触觉反馈开启**。
   - 支持自由配置：液态玻璃（关闭 / 标准 / 极清）、动态取色开关、自定义种子色板、色彩风格（鲜明 / 浸润 / 柔和 / 单色）、OLED 纯黑深色与深浅色模式。
   - 内置原生矢量图标：Android Adaptive Icon（`ic_launcher_foreground.xml` / `ic_launcher_background.xml` / `ic_launcher_monochrome.xml`）、`assets/icon.svg` 及应用内矢量品牌徽标与全套自定义 `prism_ui` `Glyph` 图标。

## 开发与构建

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
```
