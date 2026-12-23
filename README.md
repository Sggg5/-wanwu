![museum of all things banner](./docs/moat_logo_large_colorful_over_screenshot.png)

- **[Project homepage](https://may.as/moat)**

- [Download releases from Github](https://github.com/m4ym4y/wikipedia-museum/releases/)

- [Download on itch](https://mayeclair.itch.io/museum-of-all-things)

The goal of this project is to make an interactive 3d museum that is generated
procedurally, using content from wikipedia to fill exhibits. The museum is
virtually limitless, allowing you to take doors from one exhibit to another,
depending on what is linked from that wikipedia article.

The text of the article is also inserted as informative plaques on the wall, so you
can read about the exhibit while looking at the pictures from it. Images are also
pulled from wikimedia commons in the category corresponding to the article.

Every exhibit is filled with hallways to other exhibits, based on the links in the
current exhibit's wikipedia page. You'll never run out of things to explore!

## Contributing

___ANY CODE OR ASSETS CONTRIBUTED MUST BE WRITTEN BY HUMAN HANDS -- GENERATIVE AI OUTPUT IS NOT ACCEPTED INTO THIS PROJECT___

If you encounter bugs in the museum, file them on the [issues
page.](https://github.com/m4ym4y/museum-of-all-things/issues) **Please include
the platform you're running on, and the name of the exhibit that the bug
occurred in.** (screenshots are also helpful)

You may file feature requests, but keep in mind that I'm a solo developer
distributing a free project. I'll prioritize whatever I have time for and feel
motivated to work on.

~~I do not currently have any policy for allowing outside contributors to the
codebase. I might change that in the future, particularly if I pursue
localization in other languages.~~

[**Are you interested in adding your language to the Museum of All Things? Click Here!!**](docs/translation-guide.md)

There are now many contributors to this project! Feel free to submit any pull
request and I will review it. I am more likely to accept PRs that are bugfixes or
optimizations/visual upgrades. As for things that affect the creative direction
of the museum I am still a bit precious about controlling that roadmap myself so
no guarantees that those types of changes will be merged. If you are unsure, file
an issue and we can discuss it before you put too much work in.

### Currently supported languages (On main branch -- may not reflect latest release)

- English
- Portuguese
- French
- Spanish
- Japanese
- German
- Bengali
- Chinese

## Roadmap for Future Updates (Not in any order)

- Multiplayer (this one is big; don't expect it anytime soon)

## 万物博物馆（PICO VR 简体中文版）

本仓库基于开源项目 [Museum of All Things](https://github.com/m4ym4y/museum-of-all-things)（MIT 许可，Godot 4.7.1 + OpenXR）进行 PICO 原生 VR 适配与中文化改造，包名 `as.may.moat.pico`。

### 主要改造
- **简体中文与视觉**：主字体替换为京华老宋体，PICO 风格浅色毛玻璃 UI，莫兰迪色系展馆导览图，圆角拉丝不锈钢展牌与画框。
- **中文搜索与多数据源**：内置 VR 汉语拼音输入法（实时候选词），支持自动回退（维基百科 → 百度百科兜底）及克利夫兰艺术博物馆 CC0 馆藏。
- **手部追踪与腕表菜单**：基于 Godot 官方高精度手模骨骼驱动（平滑滤波），左手手背抬腕可见悬浮胶囊菜单按钮。
- **端侧 AI 3D 浮雕画作**：集成 `ZipDepth + MNN`（`android/build/src/main/java/com/moat/depth/ZipDepthPlugin.java` 与 `android/build/assets/stereo/depth_cpu.mnn`），实时生成画作深度并渲染 3D 顶点位移浮雕网格；支持在 **设置 → 画面设置 → 画作立体深度** 中无级调节（`0–30 cm`，默认 `8 cm`）。

### 安装包下载（APK）
- 由于 PICO Vibe Lab 暂不支持 Godot 项目云端自动打包，已将可安装 APK 发布至 GitHub Releases：
  - **最新版本下载**：[`MuseumOfAllThings_PICO.apk`](https://github.com/Sggg5/-wanwu/releases/latest/download/MuseumOfAllThings_PICO.apk)
  - **所有版本页面**：[`Releases`](https://github.com/Sggg5/-wanwu/releases)
- 安装方式：下载 APK 后通过 `adb install -r MuseumOfAllThings_PICO.apk` 或 PICO 助手 / 侧载工具安装到头显即可使用。

### 构建说明
- 引擎版本：**Godot 4.7.1 (OpenXR)**
- Android 导出预设：`PICO`（构建前请在 Godot 中安装对应版本的 Android Build Template 以生成被 `.gitignore` 排除的 `android/build/libs/*.aar` 模板库）。
- 自定义原生插件与模型已随仓库保留：`android/build/src/main/java/`、`android/build/jniLibs/arm64-v8a/`、`android/build/assets/stereo/`。

- Greater variety in theming and exhibit layouts
- Support for more media types, such as audio or 3d models
- ~~Support for more Wikipedia languages other than English~~ [Thank you so much to daviirodrig and all others who helped!](https://github.com/m4ym4y/museum-of-all-things/pull/59)

## Credits

All exhibit content is sourced from Wikipedia and Wikimedia commons. This game is written in the [Godot engine](https://godotengine.org). Textures are from [AmbientCG](https://ambientcg.com/).

- Creator and Programmer: [Maya](https://github.com/m4ym4y)
- App Store Publishing and Multi-Platform Support: [David Snopek](https://www.snopekgames.com/)
- Audio: [Willow Wolf @ Neomoon](https://neomoon.one) (Accepting work on game audio)
- Dramaturgy: Emma Bee Pernudi-Moon
