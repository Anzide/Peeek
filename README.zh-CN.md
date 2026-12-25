<div align="center">

<img src="docs/images/icon.png" width="128" alt="WordLens 图标">

# WordLens

**指向屏幕上的任意单词，按住一个键，即可查看释义。**

[<img src="docs/images/download.zh-CN.svg" height="48" alt="下载 Mac 版">](https://github.com/Anzide/WordLens/releases/latest/download/WordLens.dmg)

免费 · 需要 macOS 26 或更高版本 · [English](README.md)

<img src="docs/images/article.webp" width="800" alt="指针停在文章中的单词 solitude 上，按住 Command 键后显示释义，点击播放按钮可听到读音。">

</div>

阅读时遇到生词，只需用指针指向它，再按住 <kbd>⌘</kbd>。释义会直接显示在单词旁边，看完即可继续阅读，无需选中文字，也无需切换到其他应用。

## 无法选中的文字也能查

WordLens 直接识别屏幕上的文字，因此单词出现在哪个应用里都可以查。

### 视频字幕

看电影时遇到生词，不必离开播放画面。

<img src="docs/images/film.webp" width="800" alt="电影字幕上方显示单词 reluctant 的释义。">

### 游戏

遇到看不懂的任务或对白时，释义会直接显示在游戏画面上方。

<img src="docs/images/game.webp" width="800" alt="奇幻游戏的任务文字旁显示单词 ancient 的释义。">

### 漫画、照片和扫描件

只要屏幕上的文字清晰可读，就可以查词。

<img src="docs/images/comic.webp" width="800" alt="漫画对话框旁显示单词 peculiar 的释义。">

## 为外语阅读而设计

- **听到读音**：点击单词旁边的播放按钮即可听到读音，也可以设为每次查词时自动播放。可选美音或英音。
- **使用你习惯的词典**：WordLens 显示 Mac 自带的词典，包括英汉等双语词典。你可以在 macOS「词典」应用的设置中选择。
- **选择顺手的按键**：可选 Command、Option、Control 或 Shift，并可限定左侧或右侧，也可以录制快捷键。
- **使用你的语言**：界面支持简体中文、繁体中文、英语、日语、韩语、法语、德语、西班牙语、葡萄牙语、意大利语和俄语。

## 安装

1. [下载 WordLens](https://github.com/Anzide/WordLens/releases/latest/download/WordLens.dmg)，打开文件，将 WordLens 拖到“应用程序”文件夹。
2. 打开 WordLens。这一版本尚未经过 Apple 公证，所以 macOS 会提示无法验证该应用。请先关闭提示。
3. 打开“系统设置”→“隐私与安全性”，向下滚动并点击**仍要打开**。Apple 在[支持页面](https://support.apple.com/zh-cn/102445)中介绍了这一步骤。
4. 在 WordLens 窗口中点击**允许…**，并为 WordLens 打开“屏幕录制”权限。WordLens 需要这项权限才能识别指针所指的单词。如果出现退出并重新打开的提示，请照做。

完成后，指向一个单词并按住 <kbd>⌘</kbd> 约半秒即可。WordLens 会留在菜单栏中，你可以在那里更改设置或停用它。

## 隐私

- WordLens 只在查词时识别指针附近的一小块区域，图像不会保存。
- WordLens 不会记录你查过的单词。
- 播放读音时，该单词会发送给所选的语音来源，默认的 Oxford 语音由 Google 提供。macOS 语音可离线使用，不会发送任何内容。

## 常见问题

**为什么没有识别到单词？** 过小或对比度过低的文字可能无法识别。部分流媒体应用中受保护的视频可能只能识别为黑色画面，因此无法查词。

**可以使用其他词典吗？** 可以。打开 Mac 上的「词典」应用，在它的设置中选择。

**更新后为什么再次要求屏幕录制权限？** 在 WordLens 经过公证之前，macOS 可能会把新版本视为另一个应用，重新打开该权限即可。

---

WordLens 是采用 [MIT 许可证](LICENSE)的开源软件。如需自行构建，请查看[开发文档](docs/DEVELOPMENT.md)（英文）。
