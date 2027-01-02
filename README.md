# 校园助手 iOS

当前仓库已完成洗衣机与校园网（GiWiFi）模块移植、SwiftUI 柔和玻璃界面改版，并接入微信官方 OpenSDK 的 App 支付能力。XcodeGen 工程、三 Tab 启动界面、未签名 IPA 的 CI 工作流与支付兼容回退均已接入。

界面更新：新增 iOS 16 可用的轻拟物视觉层。全局使用浅蓝灰到浅紫灰的渐变背景与极淡光晕/颗粒，卡片采用 `.ultraThinMaterial`、半透明白色渐变、细高光描边和柔和阴影；主操作使用青绿色渐变胶囊按钮，退出等弱操作收为圆形玻璃图标按钮。洗衣机页采用大号余额卡、置顶待支付卡（轻微呼吸阴影）、彩色模式图标与价格标签；校园网页采用大圆环状态仪表盘、主/次操作分层和默认折叠的设备档案（仅显示“机型 · 系统”，点击展开 UA 等原始字段）。各子页面 `Form`/`List` 也统一使用渐变背景，业务逻辑、扫码、网页容器和支付流程未改动。当前视觉主题固定为浅色，以保证磨砂玻璃配色一致。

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
- 已接入微信官方 OpenSDK 2.1.1：微信预支付默认请求官方 1.0.19 IPA 使用的 `payType = 32`；只有 32 取不到支付串时才用 `payType = 31` 兼容兜底。32 返回完整的 App 支付参数（`appid` / `partnerid` / `prepayid` / `noncestr` / `timestamp` / `sign`）时，优先通过 `PayReq` 拉起微信收银台；回调结果以服务端订单/支付状态查询为准。服务端返回的 `mweb_url`、`code_url`、`weixin://` scheme 仍保留为回退。
- 31 返回的小程序 JSAPI 参数（含 `package=prepay_id=...` / `paySign` / `nonceStr` / `timeStamp`，缺 `partnerid`）不会再被当作 App 支付参数发送；客户端仅按兼容做法生成四组 `weixin://wap/pay` 候选：只在缺 `appid` 时补小程序 AppID `wxd1eab8ed00ec3c5b`，已有 `appid` 原样保留；主按钮对 31 依次尝试 wap 链接 → H5/二维码，不再用 `isWXAppInstalled` 预检或注册失败阻断发送。该链接仍不是完整 App 支付参数，可能被微信拒绝；若仍失败，请换余额 / 支付宝，或用另一台手机扫码。详见 [WECHAT-PAYMENT.md](WECHAT-PAYMENT.md)。
- 原生支付需要同时满足：签名安装后的 App 带 `applinks:` 权限、微信开放平台为该移动应用 AppID 登记了当前 Bundle ID 与 Universal Link、关联域名提供有效 AASA。仓库默认使用从胖乖生活官方客户端提取的移动应用 AppID `wxfe32bf17aed1de7a` 与官方 H5 域名 `h5.qiekj.com` 做兼容尝试；当前 Bundle ID 为 `com.lnedu.campusassistant`，若未在开放平台登记，微信会拒绝或无法回跳。完整配置和限制见 [WECHAT-PAYMENT.md](WECHAT-PAYMENT.md)。
- 扫码使用系统相机并需要相机权限；二维码展开展示、不写入相册。
- 已通过多轮 GitHub Actions 的 Release 真机架构编译、未签名打包和包结构校验；真机或模拟器的启动、页面点击与支付到账实测仍待执行。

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

最新代码验证：柔和玻璃界面改版构建 run `53244915017` 已通过（commit `29e34a3bbc3eb635f1880e3491f9158827e833af`），产物 SHA-256 `7bd500a4ffd67df23340d1c450e715a8635bb72f740301725f75b4cd95ee9607`。该结果证明代码已编译打包并通过未签名 IPA 结构校验，不代表真机启动、页面交互或微信支付到账已经实测；本轮 XCTest 未在 CI 运行。

微信配置默认读取 `BuildSupport/WeChat.xcconfig`；GitHub Actions 也可以使用仓库 Variables `WECHAT_APP_ID` 与 `WECHAT_UNIVERSAL_LINK_HOST` 覆盖默认值（两者需同时设置）。它们是普通仓库变量，不是 Secret，也不应写入 Token。

> 未签名 IPA 不能直接安装。需通过 TrollStore / AltStore / SideStore / Sideloadly 等工具自签后安装；免费 Apple ID 自签通常只有 7 天有效期，需要定期续签。

## 已知限制

- 微信官方 IPA 只在 `payType == 32` 的 `prepayParam` 上进入原生 App 支付；如果服务端对 32 也只返回 JSAPI 或兼容链接，客户端会尝试回退，但原生支付仍不会成立。
- 稳定日用还需要签名、`associated-domains` 权限、微信开放平台登记与有效的 AASA；未签名包无法完成系统级回跳。
- 完整配置和限制见 [WECHAT-PAYMENT.md](WECHAT-PAYMENT.md)。
