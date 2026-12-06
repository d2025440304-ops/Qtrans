# QuickTranslate - TODO / 架构待办

记录「不阻碍当前任务，但值得跟进」的问题。已完成项保留在历史中。

## 待办列表

### [待实测] 选中文字
- [ ] Chrome / Safari / VS Code 各 20 次，记录读取成功率；低于 80% 再评估剪贴板回退
- [ ] 授权终端辅助功能后运行 `scripts/bench.sh -n 20`，把 p50/p95 填入 `docs/PERFORMANCE.md` §12

### [Phase 7] 设置
- [ ] 快捷键录制与冲突检测（当前固定 ⌃⌘M）
- [ ] LDFY API Key 输入 UI（Keychain 读写已就绪）
- [ ] Provider 开关与“质量优先/速度优先”偏好
- [ ] 开机启动改为显式开关（当前首次启动自动注册）
- [ ] 清空缓存入口

### [工程]
- [ ] `TranslationView.swift` 拆分（1179 行、6 个类型）
- [ ] Panel 事件由 NotificationCenter 改为类型化协调器
- [ ] 组合根持有 TranslationService / DictionaryService（当前由 View 默认初始化）
- [ ] 四角缩放去掉 `window.nextEvent` 嵌套事件循环
- [ ] `TranslationCache` 负缓存：缺失的 ldfy key 不重复查询 Keychain

### [发布]
- [ ] App Icon / Assets.xcassets
- [ ] Developer ID 签名、公证、DMG
- [ ] CI：swift-format、警告门禁、xcresult 归档

## 历史

- 2026-08-16：项目启动。文档基线提交（c2cfa93）。ADR-001~010 记录于 docs/DECISIONS.md。
- 2026-08-16：Xcode 26.6 安装完成。实测免费 Google 端点可用；Apple Translation.framework 本机模型未安装。新增 ADR-011，ADR-002 标记 Superseded。
- 2026-08-17：**Phase 0 完成**（6e7be11）：工程骨架、菜单栏应用壳、Logger。
- 2026-08-17：**Phase 1 完成**（5eb0c84）：热键、即时窗口、输入聚焦、Esc 关闭、延迟埋点。
- 2026-08-17：**Phase 2 完成**（738a715）：翻译服务（免 Key Google 端点）、语言检测、debounce+取消、错误映射。实测翻译延迟 0.16~0.35s，16 项测试全过。
- 2026-12-06：选中文字改为激活前 AX 直读（不覆盖剪贴板）；单词单请求取回词典；竞速改错峰接力；新增 bench/test 脚本与基线表。
