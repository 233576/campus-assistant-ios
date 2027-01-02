# 校园助手 iOS

当前仓库已完成洗衣机与校园网（GiWiFi）模块移植、SwiftUI 原生界面改造，并接入微信官方 OpenSDK 的 App 支付能力。XcodeGen 工程、三 Tab 启动界面、未签名 IPA 的 CI 工作流均已接入；公共层彻底去重和最终交付文档将在后续阶段完成。

界面更新：全部页面与控件已改为 SwiftUI 原生 `NavigationStack`、`Form`/`List`、`Section`、`Picker`、`Toggle`、`TextField`、`Button`、`ProgressView` 等系统组件，移除自定义 `AppTheme` 卡片、按钮、输入框和选中胶囊样式；二维码业务组件与 `WKWebView` 容器保留，但外观也改用系统颜色。界面会跟随 iOS 浅色/深色模式与动态字体。

## 当前状态

- App 显示名：校园助手
- Bundle ID：`com.lnedu.campusassistant`
- 最低系统：iOS 16.0
- UI 框架：SwiftUI
- 工程生成：XcodeGen
- 入口：洗衣机 / 校园网 / 我的
- 洗衣机：短信登录 / 粘贴凭证、扫码或手填设备码、套餐下单、余额/微信/支付宝支付、订单管理、充值、运行日志与设置
- 校园网（GiWiFi）：多账号管理、状态检测与自动重连、API 认证与网页表单登录回退、绑定确认/换绑、终端档案、Portal 网页认证、日志与设置
- “我的”：统一查看和退出本机的两个模块会话；两个模块仍各自保存独立 Token，不合并账号鉴权

## 洗衣机模块说明

- 登录 Token 与手机号存入 Keychain；待支付订单信息使用 AES-GCM 加密文件保存，密钥在 Keychain。
- 已接入微信官方 OpenSDK 2.1.1：当订单返回完整的 App 支付参数（`appid` / `partnerid` / `prepayid` / `noncestr` / `timestamp` / `sign`）时，优先通过 `PayReq` 拉起微信收银台；回调结果以服务端订单/支付状态查询为准。服务端返回的 `mweb_url`、`code_url`、`weixin://` scheme 仍保留为回退。
- 若服务端只返回小程序 JSAPI 参数（含 `package=prepay_id=...` / `paySign` / `nonceStr` / `timeStamp`，缺 `partnerid`），客户端参考胖乖 Android 的兼容实现，用官方移动应用 AppID 生成 `weixin://wap/pay` 手动链接，并在支付面板提供「生成微信支付链接」（可复制、打开）。该链接不是完整 App 支付参数，可能被微信以 AppID / 签名 / 商户参数不正确拒绝；若仍失败，请换余额 / 支付宝，或用另一台手机扫码。详见 [WECHAT-PAYMENT.md](WECHAT-PAYMENT.md)。
- 原生支付需要同时满足：签名安装后的 App 带 `applinks:` 权限、微信开放平台为该移动应用 AppID 登记了当前 Bundle ID 与 Universal Link、关联域名提供有效 AASA。仓库默认使用从胖乖生活官方客户端提取的移动应用 AppID `wxfe32bf17aed1de7a` 与官方 H5 域名 `h5.qiekj.com` 做兼容尝试；当前 Bundle ID 为 `com.lnedu.campusassistant`，若未在开放平台登记，微信会拒绝或无法回跳。完整配置和限制见 [WECHAT-PAYMENT.md](WECHAT-PAYMENT.md)。
- 扫码使用系统相机并需要相机权限；二维码展开展示、不写入相册。
- 第四阶段已通过 GitHub Actions 的 Release 真机架构编译、未签名打包和包结构校验；真机或模拟器的启动与页面点击实测仍待最终验收阶段执行。

## 校园网（GiWiFi）模块说明

- 独立 `GiWifiClient` 与洗衣机 `PGClient` 并存，各自保留协议签名、登录态和 Token；不会把两个后端强行统一。
- 密码只保存在内存与 Keychain；`AccountSettings` 写入 UserDefaults 时不再编码密码。旧版本缓存中的密码字段仍可迁移读取，随后在下次保存时被不含密码的格式覆盖。
- 支持识别的功能以 `giwifi-ios` 源码范围为准，不额外声称源码中不存在的流量查询或账号中心功能。
- 本地网络探测/Portal 需要本地网络权限；保留源工程的 ATS 放宽配置以兼容局域网与 HTTP Portal，正式发布前应评估收紧。
- 第五阶段已完成代码移植并通过 GitHub Actions 编译打包（详见阶段报告）；真机上的校园网登录、Portal 回退和自动重连仍需最终验收阶段实测。

## 本地构建（macOS）

需要 macOS、Xcode 和 XcodeGen；无需 Apple 开发者账号或签名证书即可产出未签名 IPA。构建脚本会自动下载并校验官方微信 OpenSDK，不需要个人 Token 或 Apple 签名材料。

```bash
brew install xcodegen
bash scripts/ci/build-unsigned.sh
```

构建完成后会生成 `CampusAssistant-unsigned.ipa`，以及用于核对的 `ipa-listing.txt`。完整 CI 位于 `.github/workflows/ios-unsigned.yml`。

最新代码验证：微信 App/JSAPI 兼容回退构建 run `53160071823` 已通过，产物 SHA-256 `313e341538370808d69511a82b5e9af361e711a9595c387978d940fa28d0675c`。该结果证明代码已编译打包，不代表微信受理兼容链接或原生支付已在真机到账。

微信配置默认读取 `BuildSupport/WeChat.xcconfig`；GitHub Actions 也可以使用仓库 Variables `WECHAT_APP_ID` 与 `WECHAT_UNIVERSAL_LINK_HOST` 覆盖默认值（两者需同时设置）。它们是普通仓库变量，不是 Secret，也不应写入 Token。

> 未签名 IPA 不能直接安装。必须通过 TrollStore、AltStore、SideStore、Sideloadly 等工具或环境处理后安装；具体限制和最终安装说明将在交付阶段补全。

## 后续阶段

- 第七阶段：未签名打包验证、完整 README、致谢和 LICENSE
