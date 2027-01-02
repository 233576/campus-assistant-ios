# 微信 App 支付配置与已知限制

## 当前实现

- 使用微信官方 OpenSDK 2.1.1（CI 从腾讯官方地址下载，并校验 SHA-256）。
- `WashingPaySheet` 识别 App 支付参数后，通过 `WeChatPayManager` 发送 `PayReq`。
- 若服务端只返回小程序 JSAPI 参数（缺 `partnerid`，无法构造 `PayReq`），客户端参考胖乖 Android 的兼容实现，生成 `weixin://wap/pay` 手动链接；支付面板提供「生成微信支付链接」原生 Sheet（显示、复制、打开），并优先使用服务端返回的 H5 链接。
- iOS 的 `PayReq` 没有 `appId` 字段：`WeChatPayManager` 发送前会用实际使用的移动应用 AppID 调用 `WXApi.registerApp`。`BaseReq.openID` 是微信用户标识，不是 AppID，不能填成 AppID。
- `CampusAssistantApp` 处理 URL Scheme 与 Universal Link 回调；支付结果最终以服务端 `payStatus` / 查单为准，不把客户端 `errCode == 0` 当作到账。
- 仓库默认配置：
  - `WECHAT_APP_ID = wxfe32bf17aed1de7a`
  - `WECHAT_UNIVERSAL_LINK_HOST = h5.qiekj.com`
- `wxfe32bf17aed1de7a` 是从胖乖生活官方 Android 客户端 v1.154.0 的 `WXPayEntryActivity`、`WXEntryActivity`、`WechatSdkKt.wechatPay` 中核对到的移动应用 AppID，不是小程序 AppID。官方 iOS App（`com.qiekj.QEUser`）也使用同一移动应用体系。

## 胖乖 Android 兼容回退（本次新增，未验证）

胖乖 Android 在遇到小程序 JSAPI 参数时，会按 H5 入口的字段顺序拼出 `weixin://wap/pay?appid=...&noncestr=...&package=...&prepayid=...&sign=...&timestamp=...`，并在缺少 AppID 或仍是旧小程序 AppID `wxd1eab8ed00ec3c5b` 时改用 `wxfe32bf17aed1de7a`。iOS 端现在按同样的兼容思路补齐：

- `PGProtocol.wechatSchemes` 保留服务端原样给出的 `weixin://` / `wxp://` 链接，同时支持从 App/JSAPI 字段生成标准六字段候选，以及带 `partnerid` / `signType` 的备用候选。
- `PGProtocol.wechatPaymentLink` 优先返回服务端 `mweb_url` / `h5_url` 等 HTTP 链接，其次是 `code_url`，最后才是生成的 `weixin://wap/pay` 链接。
- 支付面板的「生成微信支付链接」会打开原生 Sheet，可复制链接或交给系统打开；若服务端给了 H5 链接，主按钮会优先进入应用内 H5。
- 支付宝的 `k=v&...` orderString 也会包进官方 `alipays://platformapi/startapp?appId=20000125&orderSuffix=...` 入口。

**这不是“原生 App 支付已修好”的结论。** `paySign` 是服务端按具体小程序 AppID / 参数生成的签名；把 AppID 换成移动应用 AppID 后，微信仍可能返回验签失败或“商户传入的appid参数不正确”。这条回退只能作为最后一搏，不保证日用。要稳定使用原生 App 支付，仍需服务端返回完整移动应用 App Pay 参数（`partnerid` / `prepayid` / `noncestr` / `timestamp` / `sign`），并完成下面的微信开放平台登记、签名与 AASA 配置。

## 为什么现在仍不能保证“日用”

微信开放平台的移动应用不仅校验 AppID，还校验 iOS Bundle ID、签名与 Universal Link。微信支付官方文档也要求 App 工程配置与开放平台登记一致。当前应用是：

- Bundle ID：`com.lnedu.campusassistant`
- 未签名 IPA：没有可用的签名与 `associated-domains` 权限
- 默认关联域名：`h5.qiekj.com`

而胖乖生活官方 iOS 应用的 Bundle ID 是 `com.qiekj.QEUser`。没有微信开放平台后台权限，就无法把新的 Bundle ID 登记到官方 AppID 下，也无法替该 AppID 配置本应用的关联域名。并且实测 `https://h5.qiekj.com/.well-known/apple-app-site-association` 返回 H5 页面 HTML（不是 AASA JSON），所以系统层面的 Universal Link 回跳也不成立。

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

- **本次兼容回退构建**：GitHub Actions run [`53160071823`](https://github.com/233576/campus-assistant-ios/actions/runs/53160071823)（commit `a11954a2a640822f1b03569c0e7da255c0c72805`，attempt 3）全部步骤成功，`** BUILD SUCCEEDED **`；attempt 1/2 在 runner 排队阶段被取消，未开始编译，重跑后成功。
  - 产物：`CampusAssistant-unsigned.ipa`，1,377,209 字节，SHA-256 `313e341538370808d69511a82b5e9af361e711a9595c387978d940fa28d0675c`。
  - 解包核对：`verify_ipa.py` 返回 `PASS`；arm64 真机架构，最低 iOS 16.0，无 `_CodeSignature` 与描述文件；`Info.plist` 中 `CFBundleIdentifier=com.lnedu.campusassistant`、`WeChatAppID=wxfe32bf17aed1de7a`、`WeChatUniversalLink=https://h5.qiekj.com/`，URL Scheme 已展开；二进制中包含 `weixin://wap/pay` 与 `WXApi`，`Assets.car` 存在。
  - 说明：该结果证明新增兼容回退代码已编译进包、未签名打包链路正常；**不证明**兼容链接能被微信受理，也不证明原生 App 支付已在真机到账。
- 之前的原生 OpenSDK 构建：GitHub Actions run `53153483647`（commit `55498ac741a56ad6f6cc2f9f29c2e5556feb06cb`，attempt 2）构建成功；该提交已移除误写入 `PayReq.openID` 的 `AppID`。
- Swift 编译通过，OpenSDK 2.1.1 从腾讯官方地址下载并通过 SHA-256 校验；没有影响支付链路的编译警告。
- 产物 `CampusAssistant-unsigned.ipa` 大小 1,358,505 字节，SHA-256 为 `e8ef16a018e20097c6eb0d599e1f40c4c44909789949d2644368bfd23b8156e8`。
- 解包核对：`Payload/CampusAssistant.app` 结构正确，arm64 真机架构，最低 iOS 16.0，无 `_CodeSignature` 与描述文件；`Info.plist` 中 `WeChatAppID=wxfe32bf17aed1de7a`、`WeChatUniversalLink=https://h5.qiekj.com/`、URL Scheme 也正确展开。
- 尚未在真机带微信的环境下验证 `PayReq` 拉起与到账；上面列出的微信开放平台登记、签名与 AASA 仍是“稳定日用”的前置条件。
