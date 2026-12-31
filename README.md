# SkyEngine Flutter

SkyEngine Flutter 是基于 Flutter 开发的 MRP 应用模拟器前端，通过 `dart:ffi` 加载 Rust 实现的 [SkyEngine v2](skyengine) 内核，提供 MRP 文件管理、应用商店、虚拟按键、触摸输入、画面渲染、音频播放与运行参数配置等功能。

## 功能特性

- **MRP 应用运行**：基于 SkyEngine v2 在独立原生线程中运行虚拟机，支持 RGB565 画面渲染与音频播放
- **多种交互方式**：支持 9 键、全键、方向摇杆、物理按键、触摸拖动和文本输入
- **应用管理与商店**：支持导入本地 MRP 文件、管理分辨率等运行参数，内置应用商店浏览、搜索与下载
- **独立更新机制**：支持应用与内核分别更新，互不耦合
- **本地错误日志**：自动记录闪退、启动失败、长时间单色画面等异常，方便排查与反馈
- **多平台支持**：支持 Android、Windows 和 Linux

## 下载

前往 [GitHub Releases](https://github.com/open-skyengine/skyengine-flutter/releases) 下载最新版本安装包。

## 本地构建

### 获取源码

项目使用 Git 子模块管理 SkyEngine v2 内核：

```bash
git clone --recurse-submodules <repository-url>
```

如已完成普通克隆，执行：

```bash
git submodule update --init --recursive
```

### 环境要求

- Flutter stable
- Rust stable 与 Cargo
- 对应平台的构建工具链（Android SDK/NDK、Windows C++ 桌面工具链或 Linux 桌面构建依赖）

### 运行与构建

```bash
flutter pub get
flutter run
```

构建发布包（Gradle/CMake 会自动调用 Cargo 编译原生内核）：

```bash
# Android
flutter build apk --release --target-platform android-arm,android-arm64

# Windows
flutter build windows --release
```

### 测试

```bash
flutter analyze
flutter test
```

## 许可证

本项目采用 [MIT 许可证](LICENSE)，SkyEngine 子模块同样采用 MIT 许可证，详见 [`skyengine/LICENSE`](skyengine/LICENSE)。
