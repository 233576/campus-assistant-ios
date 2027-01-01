# 校园助手 iOS

当前仓库已完成**第四阶段：洗衣机模块移植**。XcodeGen 工程、三 Tab 启动界面、未签名 IPA 的 CI 工作流和洗衣机业务模块均已接入；校园网模块和最终文档将在后续阶段完成。

## 当前状态

- App 显示名：校园助手
- Bundle ID：`com.lnedu.campusassistant`
- 最低系统：iOS 16.0
- UI 框架：SwiftUI
- 工程生成：XcodeGen
- 入口：洗衣机 / 校园网 / 我的
- 洗衣机：短信登录 / 粘贴凭证、扫码或手填设备码、套餐下单、余额/微信/支付宝支付、订单管理、充值、运行日志与设置
- 校园网：占位页，待第五阶段移植

## 洗衣机模块说明

- 登录 Token 与手机号存入 Keychain；待支付订单信息使用 AES-GCM 加密文件保存，密钥在 Keychain。
- 未签名基线不包含微信 OpenSDK。微信/支付宝按服务端返回的支付串走 `weixin://` / `alipays://`、应用内 H5、二维码或余额支付；支付结果以服务端订单/支付状态查询为准。
- 扫码使用系统相机并需要相机权限；二维码展开展示、不写入相册。
- 第四阶段已通过 GitHub Actions 的 Release 真机架构编译、未签名打包和包结构校验；真机或模拟器的启动与页面点击实测仍待最终验收阶段执行。

## 本地构建（macOS）

需要 macOS、Xcode 和 XcodeGen；不需要 Apple 开发者账号或签名证书。

```bash
brew install xcodegen
bash scripts/ci/build-unsigned.sh
```

构建完成后会生成 `CampusAssistant-unsigned.ipa`，以及用于核对的 `ipa-listing.txt`。完整 CI 位于 `.github/workflows/ios-unsigned.yml`。

> 未签名 IPA 不能直接安装。必须通过 TrollStore、AltStore、SideStore、Sideloadly 等工具或环境处理后安装；具体限制和最终安装说明将在交付阶段补全。

## 后续阶段

- 第五阶段：校园网模块移植
- 第六阶段：公共层抽取与去重
- 第七阶段：未签名打包验证、完整 README、致谢和 LICENSE
