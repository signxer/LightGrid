![光阶 LightGrid](art/Cover.png)

# 光阶 · LightGrid

把 iPhone 固定在电视前，用 Mac 控制 Android TV 依次显示 SDR、HDR10 和 Dolby Vision 8.1 色块。每轮记录中心区域的 RGB 读数，比较暗阶分离、相机饱和与参考白漂移。适合在同一设备、曝光和环境下复测。

**当前阶段为实验版。** 三端已经可以分别构建，手机与 Mac 的无线通信经过实测。电视端完整流程和不同固件的播放器兼容性仍待实机验证。软件不会写入电视画质设置。

| 平台 | 组件 | 作用 |
| --- | --- | --- |
| macOS | [光阶](mac/) | 配对、安装电视端、依次测量三种模式、汇总报告 |
| iOS | [光阶采样](ios/) | 后置主摄，自动测光后锁定曝光，读取中心 40 × 40 像素 |
| Android TV | [光阶 TV](android/) | 本地播放 36 个测试片，可独立用遥控器操作 |

## 运行条件

- Mac 需要 Xcode、Python 3.9+、Android Studio 和 Android SDK。默认使用 en0 的家庭 Wi-Fi 地址。
- iPhone 需要 iOS 18 及以上、支持自定义曝光和白平衡锁定的后置广角镜头。用自己的开发团队签名。
- 首版 ADB 控制针对小米电视大师 82 英寸 4K，代号 alita，固件 6436。其他型号可以独立运行电视应用，联动前需要适配设备校验、播放状态和 HDR 日志。仅在可信家庭网络使用。
- 网络地址和身份信息不随仓库分发。协议使用 HTTP，六位码仅用于短时配对，不加密流量。关闭窗口即停止接收；不要把 8765 或 ADB 5555 暴露到公网。

## 从源码开始

1. 在 Android Studio 安装 SDK Platform 37.0、Build Tools 36.0.0 和 Platform Tools。路径见 [电视构建脚本](android/build.sh)。在仓库根目录执行以下命令，按提示填写电视的局域网 IPv4 地址，不含端口。

```sh
printf '电视 IPv4 地址 > '
read -r TV_IP
printf '%s\n' "$TV_IP" > ~/.lightgrid-tv
bash android/build.sh
bash mac/build.sh
open ~/Applications/LightGrid.app
```

2. 打开 [iOS 工程](ios/Phone.xcodeproj)，在 Signing & Capabilities 选择个人团队，修改成唯一的 Bundle Identifier。连接 iPhone 并在 Xcode 点击 Run。首次启动按系统提示授权开发者、相机和本地网络。开发签名到期后需要再次签名。
3. 电视启用 ADB 并确认 Mac 的调试授权。在 Mac 点击「安装电视端」，白块仅作辅助。安装会使用自建的本地调试签名，请自行保管签名文件。
4. 竖放手机，82 英寸从约 2.5 米起步，按手机线框调整，镜头正对中心，避开反光。输入 Mac 显示的 IP 和六位码，连接并保持前台。点击「开始」，无需手动选择 ISO。
5. 测量后打开「查看报告」。结果位于 ~/Movies/LightGrid/测量报告。每轮包括 12 个色块和一次参考白复测。未确认实际模式时，结果会标记为需复核。

## 怎样解读结果

中心窗口占画面面积的 1/9，背景为黑色。SDR 使用 Rec.709，HDR10 使用 BT.2020 容器与 PQ，Dolby Vision 8.1 使用 HDR10 兼容基层和生成的 RPU。素材为自制对照图，未经过杜比认证。播放器可能回退至 HDR10，实际格式请核对电视提示与日志。

手机返回的是相机处理后的编码值。每种模式单独测光，曝光不同的原始读数不能直接比较。相机 RGB 不能直接当作标准白点、尼特或 ΔE。电视内置播放器也无法代表外接 Apple TV 的 HDMI 输入。请勿据此直接修改白平衡增益。

## 开发与验证

预生成的 MP4 随源码提供。常规构建不需要重新编码。运行单元测试与素材核对需要 FFmpeg 和已构建的 APK。

```sh
export PYTHONPATH="$PWD/mac"
python3 tests/autotest.py
python3 tests/paneltest.py
python3 tests/test.py
```

如需重新生成测试片，在仓库根目录准备 NumPy、带 libx265 的 FFmpeg、ffprobe 与 [dovi_tool 2.3.4](https://github.com/quietvoid/dovi_tool/releases/tag/2.3.4) 可执行文件。依次运行以下两个脚本。第二步注入并检查逐帧元数据，不能跳过。

```sh
python3 tools/patterns.py && python3 tools/verify.py
```

本项目与 Apple、小米及 Dolby 无隶属关系。所有产品名称和商标归各自所有者。反馈时请只附脱敏数据，不上传签名、配对码、住址或完整设备日志。

## 图标与横幅

在 macOS 上运行 `bash tools/icons.sh`，从 [SVG 源文件](art/LightGrid.svg) 生成三端图标、电视横幅和项目封面。

## 自动采样与取景

竖屏预览中的 16∶9 线框按屏幕宽度的 86% 绘制。距离估算采用 82 英寸屏幕宽度与相机当前视角，实际以四角对齐为准。线框用于人工定位，没有自动测距。

视频中心区域按通道去掉两端各 10% 的像素后取均值，随后检查跨帧稳定性。支持指定 14 位 Bayer 格式和曝光元数据时，手机额外读取 RAW 中心区域，只上传统计值。Mac 用独立请求标识匹配数据，自动尝试高曝光暗部复测，扣除各自的屏幕黑位并按重叠灰阶换算。增益、饱和或曝光稳定性检查失败时不合并。融合数据作为补充保存在 raw-*.json，基础检测结论仍来自视频。运行 `PYTHONPATH=mac python3 tests/rawtest.py` 可检查模拟输入及通信。尚未通过校色仪实测验证。
