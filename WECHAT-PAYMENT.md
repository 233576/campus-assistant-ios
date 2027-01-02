# 微信 App 支付配置与已知限制

## 当前实现

- 使用微信官方 OpenSDK 2.1.1（CI 从腾讯官方地址下载，并校验 SHA-256）。
- `WashingPaySheet` 识别 App 支付参数后，通过 `WeChatPayManager` 发送 `PayReq`。
- 若服务端只返回小程序 JSAPI 参数（缺 `partnerid`，无法构造 `PayReq`），客户端按胖乖 1.0.22 的兼容实现生成 `weixin://wap/pay` 候选：缺 `appid` 时补小程序 AppID `wxd1eab8ed00ec3c5b`，已给出的 `appid` 原样保留；候选按 JSAPI、去 `signType` 的 JSAPI、带 `partnerid` 的 App 形态、无 `appid` 兜底四种顺序生成。支付面板的「生成微信支付链接」原生 Sheet 显示/复制/打开其中第一条可用链接；主支付按钮的拉起顺序是原生 `PayReq` → wap 候选逐个尝试 → 服务端 H5 网页/二维码回退。
- iOS 的 `PayReq` 没有 `appId` 字段：`WeChatPayManager` 发送前会用实际使用的移动应用 AppID 调用 `WXApi.registerApp`。`BaseReq.openID` 是微信用户标识，不是 AppID，不能填成 AppID。
- `WXApi.registerApp` 只作为拉起前的准备，返回失败不会阻断后续 `WXApi.send`；不预检 `WXApi.isWXAppInstalled()`（侧载/TrollStore 环境可能误报未安装）。原生请求被微信拒绝后，支付面板会继续尝试兼容链接，再回退 H5/二维码。
- `CampusAssistantApp` 处理 URL Scheme 与 Universal Link 回调；支付结果最终以服务端 `payStatus` / 查单为准，不把客户端 `errCode == 0` 当作到账。
- 微信渠道预支付默认请求 `payType = 32`；只有 32 没有取到支付串时才请求 `payType = 31` 兼容渠道兜底，并把实际取到支付串的渠道值写回待支付订单。
- 只有 `payType == 32` 才尝试构造 `PayReq`；31 返回的 JSAPI/兼容参数只走 `weixin://wap/pay`、H5 或扫码回退，不能再伪装成 App 支付参数发给微信。
- 旧版本缓存下来、渠道值仍是 31 的微信待支付订单，在重新取支付串或重开面板时也会先请求 32，取不到支付串才回退 31。
- 仓库默认配置：
  - `WECHAT_APP_ID = wxfe32bf17aed1de7a`
  - `WECHAT_UNIVERSAL_LINK_HOST = h5.qiekj.com`
- `wxfe32bf17aed1de7a` 是从胖乖生活官方 Android 客户端 v1.154.0 的 `WXPayEntryActivity`、`WXEntryActivity`、`WechatSdkKt.wechatPay` 中核对到的移动应用 AppID，不是小程序 AppID。当前提供的胖乖 iOS 1.0.19 IPA（Bundle ID `com.pangguai.ios`）二进制里没有写死 wx AppID；它在 `WeChatPay.parse` 中从服务端 `prepayParam` 读取 `appid` 后动态注册。因此本工程的 `WECHAT_APP_ID` 仅是构建兜底配置，服务端返回的 `appid` 优先。

## 胖乖官方 IPA 与 1.0.21 / 1.0.22 兼容回退

对 `Pangguai.ipa`（Info.plist 为 1.0.19，Bundle ID `com.pangguai.ios`）的静态分析显示：

- `PaySheet.openPayTarget` 只在 `payType == 32` 时构造并发送 `WXApiObject.PayReq`；`PGProtocol.payTitle` 把 32 显示为“微信支付”，31 不是这条原生支付分支。
- `WeChatPay.parse` 从 `prepayParam` 读取 `appid` / `partnerid` / `prepayid` / `noncestr` / `timestamp` / `sign`，`partnerid` / `prepayid` / `sign` 是必需项；`appid` 非空时才 `WXApi.registerApp`。`PayReq` 没有写入 `appId`，也没有把 AppID 填进 `openID`。
- `PGClient.prePay(orderNo:payType:againFlag:)` 的 `requestPrePay` 首次调用传入空 `againFlag`，所以“缺 againFlag”不是这次 appid 报错的原因。

1.0.21/1.0.22 的兼容逻辑保留做回退：`wechatSchemes` 将支付串拍平后生成四组 `weixin://wap/pay` 候选，缺 `appid` 时补 **小程序 AppID** `wxd1eab8ed00ec3c5b`，已有 `appid` 不替换。此前把 31 当作微信主渠道会拿到 JSAPI 参数，既有缺 `partnerid` 的情况，也可能带着不属于当前移动应用的 appid，从而在微信端触发“商户传入的 appid 参数不正确”。本轮改为：

- `PGProtocol.wechatMiniAppId = wxd1eab8ed00ec3c5b` 只用于**补缺 `appid` 的 wap 兼容链接**；不再把旧小程序 AppID 或缺失 AppID 改成官方安卓移动应用 AppID `wxfe32bf17aed1de7a`，也不会替换服务端已给出的 `appid`。
- `PGProtocol.wechatSchemes` 依次生成四组候选：带 `signType` 的 JSAPI；去 `signType` 的 JSAPI；带 `partnerid`/`signType` 的 App 形态；不带 `appid` 的兜底。空值会被过滤并排序编码，重复 URL 会去重；服务端原样给出的 `weixin://`/`wxp://` 保留在先。
- `PGProtocol.wechatPaymentLink` 仍是「生成微信支付链接」按钮的便捷方法：优先返回服务端真实 H5/二维码链接，没有再返回第一条生成的 wap 链接；这不改变主支付按钮的拉起顺序。
- 主支付按钮顺序为：`payType == 32` 时原生 OpenSDK `PayReq` → `handoff.schemes` 逐个 `open` → H5 网页/二维码；`payType == 31` 时直接从 `handoff.schemes` 开始，不发送原生 `PayReq`。`PayReq` 发送被拒或微信回调失败时会继续走兼容回退。原生 `PayReq` 参数解析不要求 `nonceStr`/`timestamp`；后者缺失时用当前时间兜底。
- `WECHAT_APP_ID` / `WeChatConfiguration` 的 `wxfe32bf17aed1de7a` 只作为原生 OpenSDK 的移动应用注册配置，不再作为缺省 wap `appid` 注入。
- 支付宝的 `k=v&...` orderString 也会包进官方 `alipays://platformapi/startapp?appId=20000125&orderSuffix=...` 入口。

**本次修改只能修复“选错渠道”的客户端问题，不能替代真机与商户配置验证。** 如果 32 返回完整的移动应用 App 支付参数，客户端会按官方 IPA 的方式注册 `appid` 并发送 `PayReq`；如果服务端对 32 仍返回 JSAPI 参数或空，客户端会保留 31/wap/H5/扫码回退，但 JSAPI 参数不能直接当作标准 App 支付使用。能否稳定使用真正的原生 App 支付，仍取决于服务端 32 渠道参数、微信开放平台登记、签名与 AASA 配置。

## 为什么现在仍不能保证“日用”

微信开放平台的移动应用不仅校验 AppID，还校验 iOS Bundle ID、签名与 Universal Link。微信支付官方文档也要求 App 工程配置与开放平台登记一致。当前应用是：

- Bundle ID：`com.lnedu.campusassistant`
- 未签名 IPA：没有可用的签名与 `associated-domains` 权限
- 默认关联域名：`h5.qiekj.com`

而用户提供的胖乖生活官方 iOS 1.0.19 IPA 的 Info.plist Bundle ID 是 `com.pangguai.ios`。没有微信开放平台后台权限，就无法把新的 Bundle ID 登记到官方 AppID 下，也无法替该 AppID 配置本应用的关联域名。并且此前请求 `https://h5.qiekj.com/.well-known/apple-app-site-association` 得到的是 H5 页面 HTML（不是 AASA JSON），所以系统层面的 Universal Link 回跳也不成立。

因此本项目已经把原生 OpenSDK 调用链、参数校验、回调处理、回退路径和构建配置全部做好，但要让原生 App 支付真正稳定可用，还缺少**微信开放平台侧的应用登记与域名 AASA**，这不是单纯改代码能补上的。

## 要让原生 App 支付可用，需要做的事

### 方案 A：使用你自己的微信移动应用 AppID（推荐，完全合规）

1. 在微信开放平台创建一个移动应用，填写本应用的 iOS Bundle ID `com.lnedu.campusassistant`，申请 App 支付权限。
2. 准备一个可控制的 HTTPS 域名（例如 `https://your-domain/`），把 Universal Link 配到该 AppID，并在该域名发布 AASA：

   ```json
   {
     "applinks": {
       "apps": [],
       "details": [
         {
           "appID": "你的TeamID.com.lnedu.campusassistant",
           "paths": ["/*"]
         }
       ]
     }
   }
   ```

   文件应可无重定向访问，返回 `application/json`。
3. 在 Xcode 工程中保留 `com.apple.developer.associated-domains` 的 `applinks:<你的域名>`，URL Scheme 使用 `WECHAT_APP_ID`。
4. 在仓库 Variables 或本地 `BuildSupport/WeChat.xcconfig` 中设置：

   ```text
   WECHAT_APP_ID = wx你的移动应用AppID
   WECHAT_UNIVERSAL_LINK_HOST = 你的UniversalLink域名
   ```

5. 使用带关联域名权限的签名证书安装到真机，再测试 `PayReq` 拉起、支付回跳与服务端到账查询。

### 方案 B：把当前 Bundle ID 登记到官方 AppID

需要胖乖生活 / 企鹅科技微信开放平台管理员在 `wxfe32bf17aed1de7a` 的 iOS 配置中加入 `com.lnedu.campusassistant` 及对应 Universal Link。没有管理员操作，不能只靠客户端代码完成。

## 未签名 IPA 与日常使用

- 未签名 IPA 本身不能安装，需用 TrollStore / AltStore / SideStore / Sideloadly 等工具签名或侧载。
- Universal Link 回跳与 `applinks:` 权限依赖签名工程文件（描述文件/entitlements）和 AASA；未签名构建即使代码、Info.plist 与 OpenSDK 都在，也无法完成系统级回跳。
- 免费 Apple ID 自签通常只有 7 天有效期，且 Associated Domains / 支付回调能力受签名配置限制；若要长期日用，应使用可覆盖该 Bundle ID 与关联域名的付费开发者签名，并保证 AASA 中的 Team ID 与签名一致。
- 在原生链路尚未完成开放平台登记之前，仍可使用服务端返回的二维码、H5 或其他支付渠道；支付结果始终以服务端查单为准。

## 本地/CI 配置变量

| 变量 | 用途 | 是否 Secret |
|---|---|---|
| `WECHAT_APP_ID` | 微信开放平台移动应用 AppID（18 位、`wx` 开头） | 否 |
| `WECHAT_UNIVERSAL_LINK_HOST` | Universal Link 的域名（不含协议与路径） | 否 |

两者要么同时设置，要么都不设置以使用仓库默认值；CI 不会把它们写进构建日志。

## 已完成的构建验证

- **本轮 payType 32 修复构建**：GitHub Actions run [`53238782058`](https://github.com/233576/campus-assistant-ios/actions/runs/53238782058)（commit `1de0a7e41cef94553ec2d89c71464d7a79fc2fcd`，attempt 2）全部步骤成功，`** BUILD SUCCEEDED **`。attempt 1 因排队期间未分配到 `macos-latest` runner 被取消，尚未开始编译。
  - 产物：`CampusAssistant-unsigned.ipa`，1,383,878 字节，SHA-256 `504e7ecd53f8fb052d0166522e20d78aeecfe8b800b81ab6183e9731b554c764`。
  - 解包核对：`verify_ipa.py` 返回 `PASS`；arm64 真机架构，最低 iOS 16.0，无 `_CodeSignature` 与描述文件；`Info.plist` 中 `CFBundleIdentifier=com.lnedu.campusassistant`、`WeChatAppID=wxfe32bf17aed1de7a`、`WeChatUniversalLink=https://h5.qiekj.com/`，URL Scheme 已展开；二进制中包含 `weixin://wap/pay` 与 `WXApi`，`Assets.car` 存在。
  - 流程核对：微信支付默认请求 `payType = 32`；只有 32 的支付串会构造原生 `PayReq`，31 仅作为取不到 32 支付串时的兼容回退。官方胖乖 1.0.19 IPA 的静态证据见 `../campus-assistant-ios-analysis/WECHAT-PAYMENT-OFFICIAL-IPA.md`；服务端对 32 是否返回完整 App 参数、是否被微信受理与能否到账仍需真实订单和真机确认。
  - 说明：XCTest 9 项协议测试未在 CI 运行（本机无 Xcode，CI 仅构建 App target），构建通过不等于单测通过。
- 历史构建：
  - run `53160071823`（commit `a11954a2a640822f1b03569c0e7da255c0c72805`，attempt 3）成功验证了 `weixin://wap/pay` 兼容回退；
  - run `53153483647`（commit `55498ac741a56ad6f6cc2f9f29c2e5556feb06cb`，attempt 2）成功验证了原生 OpenSDK 构建链。
- 尚未在真机带微信的环境下验证 `PayReq` 拉起与到账；上面列出的微信开放平台登记、签名与 AASA 仍是“稳定日用”的前置条件。
