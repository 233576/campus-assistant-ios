# 校园助手 iOS

当前仓库已完成洗衣机、校园网（GiWiFi）与抢课（lnu_elytra）模块移植、SwiftUI 界面改版，并接入微信官方 OpenSDK 的 App 支付能力。XcodeGen 工程、四 Tab 启动界面、未签名 IPA 的 CI 工作流与支付兼容回退均已接入；洗衣机倒计时与校园网连接状态已接入本地 Live Activity。

界面更新：保留 iOS 16 可用的渐变背景、淡光晕和轻微颗粒，内容卡片改为纯白/深灰实色、细描边和轻阴影，把模糊材质留给系统悬浮导航层。全局主按钮与选中态统一为清新绿，橙色只用于待支付/警告，红色只用于错误/破坏性操作。洗衣机页保留大号余额卡、置顶待支付卡、彩色模式图标与价格标签；订单页重排金额、超时标签和截断订单号；日志页使用等宽字体与行距；设置页使用卡片分组；校园网页保留大圆环状态仪表盘，并简化认证主按钮、设备档案单行摘要与展开 UA。收银台标题统一为“确认支付”，金额居中，支付方式改为下划线 Tab；主支付按钮、查状态、更多菜单和右上角撤销分层展示，开发者信息默认折叠，二维码增加 16pt 白色留白，余额卡改用主题色。各子页面 `Form`/`List` 使用统一渐变背景，支持系统深色模式。业务逻辑、扫码、网页容器和支付协议未改动。

弹窗交互更新：撤销订单、撤销待支付订单、退出账号、删除校园网账号等破坏性操作统一使用系统居中 Alert，危险按钮标红并使用“撤销订单 / 退出账号 / 删除账号”等结果式文案，取消按钮使用“保留订单 / 保持登录 / 保留账号”；套餐下单确认改为可拖动、支持半屏和全屏的 Sheet，先展示套餐、价格、当前洗衣机与支付方式，再创建订单并进入收银台。这样在 iPad 上不再出现锚点错位的气泡弹窗，也不会遮住顶部金额和关闭按钮。

## 当前状态

- App 显示名：校园助手
- Bundle ID：`com.lnedu.campusassistant`
- 最低系统：iOS 16.0
- UI 框架：SwiftUI
- 工程生成：XcodeGen
- 入口：洗衣机 / 校园网 / 抢课 / 我的
- 洗衣机：短信登录 / 粘贴凭证、扫码或手填设备码、套餐下单、余额/微信/支付宝支付、订单管理、充值、运行日志与设置
- 校园网（GiWiFi）：多账号管理、状态检测与自动重连、API 认证与网页表单登录回退、绑定确认/换绑、终端档案、Portal 网页认证、日志与设置
- 抢课（lnu_elytra）：岭南教务账号或 Cookie 登录、课程关键词手动查询与选课、多任务自动抢课（并行/顺序策略、限流与网络退避、重试间隔）、任务进度与内存日志；导航栏标题固定为“抢课”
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

## 抢课模块说明

- 功能参考并移植自 [mcitem/lnu_elytra](https://github.com/mcitem/lnu_elytra) 的 SwiftUI 重写实现，进入新的 `Features/CourseGrab` 目录；教务协议、RSA 登录参数加密、HTML 解析、选课请求、自动抢课状态机与重试策略保留原逻辑。
- 与校园助手共享 `AppPalette`、`AppBackground`、实色卡片和 Tab 容器；教务会话、CSRF/Cookie、自动任务与日志只保存在本次运行的内存中，退出 App 后不持久化。
- 最低支持 iOS 16：将原 port 的 Observation/Observable 改为 Combine `ObservableObject`，并替换 iOS 17 才支持的 `onChange` 重载。 
- 抢课请求直接连接学校教务系统，可能受选课时间窗口、学校服务器策略、网络环境与登录失效影响；客户端不保证中签或绕过学校限流。自动抢课必须以学校允许的方式使用。
- 上游 lnu_elytra 及本仓库均按 GNU AGPL-3.0 分发，完整条款见仓库根目录 `LICENSE`；再分发或公开修改版本时请保留版权、许可声明并提供对应源代码。

## 实时活动（Live Activities）

- 主 App 的 `Info.plist` 已设置 `NSSupportsLiveActivities = YES`；`CampusWidget` Widget Extension（`com.lnedu.campusassistant.CampusWidget`）随主 App 嵌入 `PlugIns/CampusWidget.appex`，部署目标与主 App 同为 iOS 16.0。主 App 与扩展的工程配置均声明 App Group `group.com.campus.app`。
- 洗衣机：余额扣款成功、预支付返回已支付、余额收银台支付成功与查单确认已支付这几条业务路径，都会在订单列表刷新后启动或复用洗涤 Live Activity；现有每秒计时器驱动进度更新，管理器内部做 5 秒节流；同一台机器同一位置的运行中 Activity 不重复创建。倒计时结束且没有其他运行中订单时结束该 Activity。App 重启或重新拉取订单后，如果没有运行中的订单，会清理上次会话残留的活动；如果仍有运行中订单，会补建活动。
- 校园网：通过 `NWPathMonitor` 监听 Wi-Fi 路径，并监听 `GiWiFiStore.state` 的认证状态变化；路径从未连通变为已连通时只读调用一次 `refreshState()` 复查认证结果，不改变自动重连与认证流程。只有在认证成功且 Wi-Fi 链路可用时才启动/更新 Wi-Fi Live Activity；启动后尚未检测、未连接、离开 Wi-Fi 或切换账号时会结束并清理旧活动，避免打开 App 就常驻「未连接」灵动岛。IP 仅取 `en0`，避免显示蜂窝地址。
- Wi-Fi 信号格数是近似显示：iOS 公共 API 不提供普通 App 可用的 Wi-Fi RSSI；在线且链路可用时为 4 格，仅链路可用但未认证时为 2 格，断开时为 0 格。它不代表真实信号强度。
- Live Activity 使用本地更新（`pushType: nil`），要求设备为 iOS 16.1 或更高版本并开启“实时活动”。App 被系统挂起或终止后，本地更新会停止，不能当作后台推送监控。
- 未签名 CI 在构建时仍显式清空 `CODE_SIGN_ENTITLEMENTS`，以保持产物完全未签名，因此交付的 IPA 不嵌入 App Group entitlement。要让主 App 与扩展真正共享 App Group，需要用已包含该 App Group 的签名/描述文件重签名（或在重签名工具中注入匹配的 entitlements）；免费 Apple ID 自签通常无法注册任意 App Group，需要在 Apple 开发者账号中配置。

## 本地构建（macOS）

需要 macOS、Xcode 和 XcodeGen；无需 Apple 开发者账号或签名证书即可产出未签名 IPA。构建脚本会自动下载并校验官方微信 OpenSDK，不需要个人 Token 或 Apple 签名材料。

```bash
brew install xcodegen
bash scripts/ci/build-unsigned.sh
```

构建完成后会生成 `CampusAssistant-unsigned.ipa`，以及用于核对的 `ipa-listing.txt`。完整 CI 位于 `.github/workflows/ios-unsigned.yml`。

抢课整合构建验证：GitHub Actions run `53256375129` 已通过（commit `cdd465d8334b1ded504c764b2f7b82bba03c4d2b`），产物 SHA-256 `47ad5b0e5a1cd82e3391927e8ba00a4833ae084e98b77dd9429a39bc71723d3d`。发布前本地静态校验 `swift_files=67 parse_error_files=0`；GitHub Actions 的未签名 IPA 结构校验为 PASS（arm64 真机架构、无 `_CodeSignature` 与描述文件）。该结果证明代码已编译打包，不代表真机启动、页面交互或抢课选课已实测；抢课整合当轮尚未在 CI 运行 XCTest，后续已补齐（见下）。此前弹窗交互改版构建 run `53251930004`（commit `ae6d767e2f38fb469fab7af77b57235c76cbbebf`，SHA-256 `73967d07fc752dd53d1c55d19ed67021c1893073f4b5ef6c40d5779095462984`）也已通过。

Live Activity 业务接入构建验证：GitHub Actions run `53288734262` 已通过（commit `cc4a089ffc5fb69692466904044ade69f10e2a4b`），产物 SHA-256 `c52dd297f9ddf02d7c358864512f6e9ecf542e0ce723fd0ec5d05523270ee6b3`。主 App 与 `CampusWidget.appex` 均为 arm64 真机架构，包内无 `_CodeSignature` 或描述文件；主 App 的 `NSSupportsLiveActivities` 为 true，扩展为 `com.apple.widgetkit-extension`。这仅证明编译与包结构，真机灵动岛显示、后台更新和 App Group 共享尚未实测。

CI 单元测试验证：GitHub Actions run `53299092009`（commit `7187ab8b94ef65983106118cf10b722e89534bf1`）的单元测试与未签名打包两个 job 均通过，68 个 XCTest 全部通过、0 失败；同一 run 的 `CampusAssistant-unsigned.ipa` SHA-256 为 `f811ceacdb3bb7bb845d0a84e6a36061a4f0a4ae4e9e91323ffa8a8e659a6a8d`。该轮同时修复了 `WeChatPayRequest` 在服务端缺少 `nonceStr`/`timestamp` 时未补齐字段的问题，并修正了非法 Base64 RSA 参数应报 `.base64Decode` 的测试预期。客户端补齐仅保证传给 OpenSDK 的请求字段完整，微信原生支付仍以服务端签名字段齐全、签名有效及真实设备/签名环境为准。

灵动岛常驻问题修复构建验证：GitHub Actions run `53313227468`（commit `eedb42bb82591006b4c2c2feadd7a91a2380bd32`）全部步骤通过，68 个 XCTest 全部通过、0 失败；`CampusAssistant-unsigned.ipa` 大小 2,296,813 bytes，SHA-256 `46eb02d6214914881aac04f9b09fefc6182134780fdf899f1d14dd9d60afe7c1`。该轮修复校园网在启动或刷新时无条件创建“未连接”灵动岛的问题：只有认证成功且 Wi-Fi 链路可用时才启动或更新 Wi-Fi Live Activity，未检测、未连接、离开 Wi-Fi 或切换账号时结束并清理旧活动；洗衣完整刷新时，如没有运行中订单则清理残留，仍有运行中订单则补建。为避免 macOS runner 排队导致独立测试 job 被取消，workflow 已把单元测试合并到构建 job（先上传 IPA 与构建日志，再运行测试并上传测试日志）。解包结构校验 PASS：主 App 与 `CampusWidget.appex` 均为 arm64 真机架构，包内无 `_CodeSignature` 或描述文件；真机灵动岛显示、后台更新和 App Group 共享仍未实测。

微信配置默认读取 `BuildSupport/WeChat.xcconfig`；GitHub Actions 也可以使用仓库 Variables `WECHAT_APP_ID` 与 `WECHAT_UNIVERSAL_LINK_HOST` 覆盖默认值（两者需同时设置）。它们是普通仓库变量，不是 Secret，也不应写入 Token。

> 未签名 IPA 不能直接安装。需通过 TrollStore / AltStore / SideStore / Sideloadly 等工具自签后安装；免费 Apple ID 自签通常只有 7 天有效期，需要定期续签。

## 已知限制

- 微信官方 IPA 只在 `payType == 32` 的 `prepayParam` 上进入原生 App 支付；如果服务端对 32 也只返回 JSAPI 或兼容链接，客户端会尝试回退，但原生支付仍不会成立。
- 稳定日用还需要签名、`associated-domains` 权限、微信开放平台登记与有效的 AASA；未签名包无法完成系统级回跳。
- 完整配置和限制见 [WECHAT-PAYMENT.md](WECHAT-PAYMENT.md)。

## 致谢与第三方声明

- [pangguai-ios](https://github.com/233576/pangguai-ios)：洗衣机登录、设备扫码/选套餐、支付与订单功能参考。
- [giwifi-ios](https://github.com/233576/giwifi-ios)：GiWiFi 校园网认证、账号管理与 Portal 流程参考。
- [lnu_elytra](https://github.com/mcitem/lnu_elytra)：抢课模块的教务协议与自动选课功能参考；本项目采用其 SwiftUI 重写版 `lnu_elytra_ios` 的代码移植。上游按 AGPL-3.0 许可，本仓库同样采用 AGPL-3.0。
