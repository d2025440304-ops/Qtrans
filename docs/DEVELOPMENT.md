# QuickTranslate Development Workflow

## 1. 每次任务开始前

Agent 必须：
1. 阅读 AGENTS.md
2. 阅读与任务相关的 docs
3. 检查当前 Git 状态
4. 检查当前项目是否可编译
5. 理解现有实现
6. 明确本次任务范围

## 2. 任务拆分

一次只解决一个清晰的问题。

推荐：

```text
Task
↓
Implement
↓
Build
↓
Test
↓
Review
↓
Commit
```

不要一次实现大量互不相关的功能。

## 3. 修改前

回答以下问题：
- 当前代码在哪里？
- 为什么要修改？
- 修改会影响哪些模块？
- 有没有已有抽象可以复用？
- 是否会影响性能？
- 是否需要测试？

## 4. 实现后

必须：
- Build
- Run
- Test
- 检查 Warning
- 检查 Runtime Error
- 检查相关边界情况

一条命令完成构建、全量测试与警告汇总：

```bash
scripts/test.sh
```

## 5. 性能相关任务

必须提供实际测量结果。

```bash
scripts/bench.sh -n 20      # 热键 → 窗口上屏（自动；需辅助功能授权）
scripts/bench.sh --manual   # 无权限时手动按热键
```

结果记录到 `docs/PERFORMANCE.md` §12 的基线表。

禁止只说：
- “应该很快”
- “性能没问题”
- “基本没有延迟”

应该尽可能记录：
- measured latency
- memory
- CPU
- request duration

## 6. 翻译相关任务

必须使用 TRANSLATION.md 中的质量要求。

至少测试：
- 普通句子
- 技术句子
- 单词
- Code Mixed Text

## 7. 修改原则

优先小改动。

不要因为一个小功能重写整个模块。

## 8. 遇到架构问题

如果问题阻碍当前任务：

解决。

如果不阻碍当前任务：

记录到：

```text
docs/TODO.md
```

不要擅自扩大任务范围。

## 9. 完成汇报

每次任务完成后报告：

```text
Completed:
- ...

Changed:
- ...

Tests:
- ...

Build:
- Passed / Failed

Known Issues:
- ...

Next Recommended Task:
- ...
```

## 10. Git

推荐每个独立阶段保持可回滚。

Commit 应该表达实际变化，例如：

```text
feat: add global hotkey manager
feat: add translation service
fix: cancel stale translation requests
perf: reduce window activation latency
test: add translation provider tests
```
