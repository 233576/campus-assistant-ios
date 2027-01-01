# 校园助手 iOS

当前仓库处于**第三阶段空壳脚手架**：已完成 XcodeGen 工程配置、三 Tab 启动界面和未签名 IPA 的 CI 工作流；洗衣机、校园网和公共层业务代码将在后续阶段接入。

## 当前状态

- App 显示名：校园助手
- Bundle ID：`com.lnedu.campusassistant`
- 最低系统：iOS 16.0
- UI 框架：SwiftUI
- 工程生成：XcodeGen
- 入口：洗衣机 / 校园网 / 我的

## 本地构建（macOS）

需要 macOS、Xcode 和 XcodeGen；不需要 Apple 开发者账号或签名证书。

```bash
brew install xcodegen
bash scripts/ci/build-unsigned.sh
```

构建完成后会生成 `CampusAssistant-unsigned.ipa`，以及用于核对的 `ipa-listing.txt`。完整 CI 位于 `.github/workflows/ios-unsigned.yml`。

> 未签名 IPA 不能直接安装。必须通过 TrollStore、AltStore、SideStore、Sideloadly 等工具或环境处理后安装；具体限制和最终安装说明将在交付阶段补全。

## 后续阶段

- 第四阶段：洗衣机模块移植
- 第五阶段：校园网模块移植
- 第六阶段：公共层抽取与去重
- 第七阶段：未签名打包验证、完整 README、致谢和 LICENSE

