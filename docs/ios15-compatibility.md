# iOS 15 兼容性

本分支将主应用和 Swift Package 的最低部署目标降至 **iOS/iPadOS 15.0**。需要使用 Xcode 15+（Swift 5.9+）重新编译、签名安装。修改源码不会改变上游已有 IPA 的最低系统要求。

## 适配内容

- 主应用的 Debug、Release 配置及工程生成脚本均使用 iOS 15.0；重新生成工程后仍保留此设置。
- 版本记录与更新详情在 iOS 15 使用单列 `NavigationView`，iOS 16+ 使用 `NavigationStack`。
- 仪表二维码扫描使用 `AVCaptureSession`，支持 iOS 15；相机权限拒绝或相机不可用时可继续粘贴二维码原文。读取成功、取消和离开页面时停止相机。
- iPad 全屏在 iOS 15 使用 `attemptRotationToDeviceOrientation()`，按设备实际方向旋转；iOS 16+ 保留场景旋转请求。
- 凯越 450RR 的超时计时使用 `mach_continuous_time()`，支持 iOS 15，并继续在设备休眠期间计时，不受系统时间调整影响。
- 实时活动、灵动岛和 App Intent 保留系统版本检查。实时活动扩展最低版本仍为 iOS 16.2，在 iOS 15 上不运行；iOS 15 可用现有 `carwithin://` URL 打开或控制应用。

## 编译检查

在装有 Xcode 15+ 的 Mac 上执行：

```sh
bash Tools/check_ios15.sh Release
bash Tools/check_ios15.sh Debug
```

脚本重新生成工程、运行现有核心测试与凯越 450RR 协议测试、编译未签名 arm64 应用，并检查产物的 `MinimumOSVersion`、Mach-O 最低系统版本，以及 ActivityKit/AppIntents 的弱链接。不要向整个工程传入 `IPHONEOS_DEPLOYMENT_TARGET=15.0`，以免同时降低实时活动扩展的部署目标。

脚本检查成功后生成 `build/ios15-Release/CarWithin-iOS15-Release-unsigned.ipa`（Debug 命令对应 Debug 路径），需要自行签名并配置配件认证身份。

`.github/workflows/ios15.yml` 提供相同的 macOS 编译检查，并在 Release 构建成功后上传未签名 IPA。在 Actions 中运行 **iOS 15 compatibility**，成功后可下载 `CarWithin-iOS15-unsigned` 附件。

本次源码与构建流程已提交到 [jony0321/CarWithin](https://github.com/jony0321/CarWithin)，并核对了远端文件内容。2026 年 12 月 6 日，[构建页面](https://github.com/jony0321/CarWithin/actions/workflows/ios15.yml) 显示 **“GitHub Actions is currently disabled for your account.”**，要求联系 [GitHub Support](https://support.github.com/)。这是账号级限制，目前没有构建运行记录或 IPA 产物；需恢复账号的 Actions 权限后才能启动云端编译。

## 验证状态

初次适配在 Windows 上完成。随后用户通过 Mac/Xcode 成功编译构建 22，并安装到 iPhone 12 Pro / iOS 15.4.1。补齐 CarWithin 上游公开包中的原有身份资源后，用户确认身份已载入，界面显示“准备就绪”。这只确认安装和身份载入，尚不能据此认定 CarPlay 音视频、后台或车辆投送均已通过实测。

当前新增的有线 CarLife 构建 23 仍待 Xcode 编译与雅阁实车验证，具体边界见 [有线 CarLife 说明](wired-carlife-ios15.md)。

在 iOS 15 的 iPhone/iPad 签名安装后，需要确认：

1. 冷启动、设置、车辆配对、版本记录、版本详情与返回操作正常。
2. 相机首次授权、拒绝授权、有效/无效二维码、取消扫码及再次进入扫码页面正常。
3. iPad 横竖屏、进入/退出视频全屏正常。
4. 本机 CarPlay 启动、出画、触控、声音、Siri/通话及反复停止/重连正常。
5. 画中画、切到后台、锁屏后恢复，以及实际使用的仪表输出正常。
6. iOS 15 隐藏实时活动设置；iOS 16.2+ 仍可使用实时活动。

CarWithin 的本机 CarPlay 依赖私有接口与有效配件认证身份。源码不包含认证身份；沿用 [源码构建说明](../SOURCE-BUILD.md) 中的身份导入及签名流程。
