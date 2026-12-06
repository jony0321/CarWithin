# iOS 15 有线 CarLife（实验）

目标设备为用户的 **iPhone 12 Pro / iOS 15.4.1 + 十代半雅阁原厂有线 CarLife**。用户已确认官方百度 CarLife 可以通过数据线连接车机。2026 年 12 月 6 日，用户确认补齐原项目身份资源的 iOS 15 包已能载入身份，界面显示“准备就绪”。这不代表有线投送已验证。

本次有线实验源码构建号为 **23**，此前已安装的身份修复版为构建 **22**。本地交付的 `CarWithin-iOS15-Wired-b23-Xcode.zip` 包含已确认可载入的身份资源，并在其工程中配置好资源引用；该本地包不作为公开源码附件。解压后用 Mac 上的 Xcode 打开 `TDSCarKit.xcodeproj`，选择原来的开发团队和 Bundle ID，继续使用之前成功的签名流程。

## 使用

1. 安装从本次源码重新编译、签名的版本；此前只补齐身份的 IPA 没有新增有线功能。
2. 打开设置，将“当前输出”选为 **CarLife**，进入“输出设置”，将“连接方式”选为 **USB 有线（实验）**。
3. 保留本机 CarPlay 的有效 Wi-Fi 预设。当前本机 CarPlay 启动仍需可用的 USB 网络或 Wi-Fi IPv4 地址；CarLife 输出端不要求手机与车机连接同一个 Wi-Fi。
4. 解锁 iPhone，用可传数据的 Lightning 线连接车机的 CarLife USB 口，退出官方百度 CarLife，打开车机上的 CarLife，再点击“启动本机 CarPlay”。
5. 界面依次报告等待 USB、协议握手及发送画面。没有收到车机连接时不会显示连接成功。

有线模式传输 H.264 视频、触控和按键。声音继续使用现有 iPhone／车机蓝牙输出，没有增加 CarLife USB 音频。

## 实现与边界

- **EAN 配件流**：通过 `ExternalAccessory` 的 `EASession` 打开车机实际提供且已在应用声明的协议，采用 8 字节大端通道/长度头封装现有 CarLife 数据帧。输入可分片或合并；长度和通道受限，输出处理部分写入、积压、超时和断线。
- **USB 网络**：保留 CarLife 7240/8240/9240/9241/9242/9340/9440 端口，有线模式禁止 Wi-Fi 和蜂窝传输；车机与 iOS 需要先建立可用 USB 网络接口。
- **USBMux 转发**：额外在本机回环地址监听 7200/8200/9200/9201/9202/9300。它依赖车机提供相应端口转发；应用本身不实现车机 USB 主机驱动。具体固件的远端端口映射仍需验证。
- 三条路径只共用一台车机的会话，不将不同传输的通道混在同一会话中。通道断开会释放触控状态。
- 有线模式上报 iOS 设备信息，并分别使用 NCM iOS=4、EAN=7、USBMux=8 的连接类型；原无线方式保留类型 5。

工程暂以 `com.baidu.carlife` 作为可配置的配件协议默认值，**尚未确认雅阁实际声明的协议名**。日志会显示已连接配件的协议列表。如果实际协议不同，在 Xcode 修改 `TDS_CARLIFE_EA_PROTOCOL`，或重新生成工程：

```sh
TDS_CARLIFE_EA_PROTOCOL='车机实际提供的协议名' python3 Tools/generate_project.py
```

协议名必须来自实际配件。声明协议名不等于获得车机授权；某些固件可能只接受官方 CarLife 应用。有线模式是对系统已经提供的 USB 网络／配件流的接入，尚不能保证该雅阁固件会开放可用通道。

## 身份导入

增加“设置 → CarPlay → 配件认证身份 → 从文件导入身份”。同一次选中 `certificate.p7b`、`leaf.cer`、`private.x963` 三个匹配文件，校验通过后存入本机 Keychain。导入期间需停止 CarPlay。HTTPS 的 P12 证书导入与此入口分别处理。

参考了 [DiPlay 的本地身份实现](https://github.com/shihabal3amri/DiPlay/blob/main/shared/src/main/java/com/shilapi/xcertplay/mfi/LocalMfiAuthenticationClient.kt)及[身份资源说明](https://github.com/shihabal3amri/DiPlay/blob/main/README.zh-CN.md)。DiPlay 的发布 APK 带有实验性身份，但其源码和普通 CI 构建不包含私钥；并非去除了认证要求。此次已交付的身份修复包使用的是 CarWithin 自身上游公开 IPA 的原有资源。

身份文件只在本机处理，不提交到 GitHub 或公开源码附件。新构建可在本地 `App/BundledIdentity/` 放置已验证的身份后生成工程，或在手机上通过上述入口导入。

## 验证

- 已完成修改文件的静态语法检查、工程源文件引用、iOS 15.0 部署配置和 plist 检查。
- 新增 USB 封包的固定字节向量、所有分片边界、混合通道、粘包和非法长度测试。
- 扩展现有 CarLife smoke 检查，覆盖 USBMux 回环控制通道的实际 TCP 握手；`Tools/check_ios15.sh` 会运行核心测试与 CarLife 检查，再构建应用。
- 当前 Windows 环境无法执行上述 Swift/Xcode 检查。**新功能尚未通过 Xcode 编译，也未在雅阁实车上验证；没有生成有线版 IPA。**

下一次实车验证需记录：系统是否列出 USB 配件协议、是否创建 USB 网络地址、车机协议版本、是否请求视频、首帧及触控、拔线重连、蓝牙声音。相关状态可在“设置 → 诊断与实验”查看日志。

协议依据：[Baidu 车机端 EAN 封装](https://github.com/674809/carlife/blob/master/CarLife-Android-Vehicle/src/com/baidu/carlifevehicle/connect/EanConnectManager.java)、[连接类型](https://github.com/674809/carlife/blob/master/CarLife-Android-Vehicle/src/com/baidu/carlifevehicle/connect/ConnectManager.java)、[本机端口](https://github.com/674809/carlife/blob/master/CarLife-Android-Vehicle/src/com/baidu/carlifevehicle/CommonParams.java)。已有无线会话实现继续基于 OpenXPlay-Stream。
