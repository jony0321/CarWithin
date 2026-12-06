# 源码构建说明 / Build from source

## iOS

公开 iOS 版本 **1.0.7（构建 19）** 对应 `v1.0.7` 标签。应用版本与构建号来自 `App/Info.plist`。 [iOS 源码标签](https://github.com/xmz28/CarWithin/tree/v1.0.7) · [iOS 发布与源码附件](https://github.com/xmz28/CarWithin/releases/tag/v1.0.7)

本分支需要 Xcode 15 或更高版本（Swift 5.9+），最低部署目标为 iOS/iPadOS 15.0。实时活动扩展保持 iOS 16.2，在 iOS 15 上不提供实时活动与灵动岛。项目包含中英文界面资源、浏览器接收页、支持名单资源及完整第三方许可。请从同一版本的标签或源码附件构建，不混用其他版本的 Swift 文件和资源。

```sh
python3 Tools/generate_project.py
xcodebuild -project TDSCarKit.xcodeproj -scheme TDSCarKit \
  -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO \
  -derivedDataPath build/source
```

用于自己的设备时，在 Xcode 设置自己的开发团队与 Bundle ID 并签名。生成脚本保留本地选择，也可用 `TDS_DEVELOPMENT_TEAM` 与 `TDS_BUNDLE_IDENTIFIER` 配置。源码的开发团队为空，不包含 Apple 签名材料。

本分支的 iOS 15 适配、编译检查命令与实机验证状态见 [iOS 15 兼容性](docs/ios15-compatibility.md)。在 Mac 上运行 `bash Tools/check_ios15.sh Release` 可执行核心测试、未签名构建及产物最低系统版本检查。

有线 CarLife 实验实现、车机协议配置和身份导入入口见 [iOS 15 有线 CarLife](docs/wired-carlife-ios15.md)。该新增功能仍待 Xcode 编译和雅阁实车验证。

公开源码不包含配件认证身份、私钥或证书。没有身份仍可编译，但实际本机 CarPlay 连接需要有效身份。可把自己的 `certificate.p7b`、`leaf.cer`、`private.x963` 放到 `App/BundledIdentity/` 后重新生成工程，或在 App 的“设置 → CarPlay → 配件认证身份”同时选择这三个文件导入 Keychain。原 `Documents/IdentityImport` 方式仅供使用 `--import-mfi-identity` 启动参数的开发调试。安装包沿用先前公开 IPA 已有的认证资源；这些资源不包含在公开源码附件，也不属于代码许可证的授权范围。内置文件可以从安装包提取，不应视为不可导出的秘密。

English: use the same source revision and bundled resources. Run the commands above for an unsigned arm64 Release build, or configure your own team and bundle identifier for device signing. Accessory credentials and Apple signing material are excluded. The project can compile without credentials, but a working CarPlay session requires a valid accessory identity. Local identity resources can be staged before running the generator; they must not be committed to a public repository.

The combined distribution is AGPL-3.0-only. See `LICENSE`, `THIRD_PARTY_NOTICES.txt`, `LICENSES`, `ThirdParty`, `App/KCP-LICENSE.txt` and `App/ANTBMS-LICENSE.txt`.

Public unsigned builds must specify PRODUCT_BUNDLE_IDENTIFIER=com.hanlinzhou.SameDeviceCarPlayPoC. The maintainer device build uses com.xmz28.SameDeviceCarPlayPoC independently; App/Info.plist remains the sole version source.

## Android

公开 Android 版本 **1.0.7（构建 3）** 对应 `android-v1.0.7` 标签。复现 APK 时，打开该标签或源码 ZIP 中的 `android/` 项目。 [Android 构建说明](android/README.md#从源码构建) · [Android 对应源码](https://github.com/xmz28/CarWithin/tree/android-v1.0.7/android) · [源码 ZIP](https://github.com/xmz28/CarWithin/releases/download/android-v1.0.7/CarWithin-Android-1.0.7-source.zip)
