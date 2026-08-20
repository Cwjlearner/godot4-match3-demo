# Codex 会话启动模板

> 每次开启新的 Codex 会话时，使用此模板初始化上下文。
> 确保 Codex 从一开始就具备正确的工程流程意识和项目上下文。

---

## 模板 A：标准启动（推荐）

```
# 新会话启动

## 1. 加载工程规范
请先阅读以下文档，理解并严格遵守其中的工作流程：
- docs/ENGINEERING_GUIDE.md（工程指引总览）
- docs/prompts/codex_system_prompt.md（系统提示词）
- docs/templates/work_order_template.md（工单模板）

## 2. 加载项目上下文
- 项目类型：Godot 4.6 消消乐游戏
- 项目路径：C:\Users\Lenovo\Documents\消消乐项目
- 核心架构：MVC（BoardModel 逻辑层 / BoardView 表现层 / GameController 控制层）
- 通信机制：EventBus 信号驱动，跨模块低耦合

## 3. 加载当前状态
- 读取 docs/issues/issue_log.md 了解未解决问题
- 读取最近的修改记录（如有）

## 4. 确认工作模式
- 所有开发任务必须先走工单流程
- 交付前必须通过三道 Review
- 发现问题必须录入 IssueLog

请确认已理解以上规范，然后等待我的第一个开发需求。
收到需求后，你将先创建工单，再开始执行。
```

---

## 模板 B：快速启动（延续性会话）

```
# 会话恢复

## 当前任务上下文
- 上一会话完成的工单：WO-001（粒子池优化）✅
- 上一会话未完成的工单：WO-003（组合技 Bug 修复）🔧

## 遗留问题
- ISSUE-001：ComboHandler 组合技动画跳过 🔧
- ISSUE-002：task_positions 不同步 🔧

## 待处理工单
- WO-003：组合技 Bug 修复（优先级 P0）
- WO-004：WeatherLayer setter 修复（优先级 P2）
- WO-005：FloatingText 字体配置应用（优先级 P3）

## 规范提醒
请读取 docs/ENGINEERING_GUIDE.md 确认工作流程。
新工单必须先填写模板，修复完成后走三道 Review。
```

---

## 模板 C：专项任务启动

```
# 专项任务启动

## 任务类型：代码全面审查

## 审查范围
- scripts/core/（逻辑层）
- scripts/game/（编排层）
- scripts/view/（表现层）
- scripts/autoloads/（服务层）

## 审查重点
1. 类型安全（所有函数的参数和返回值类型）
2. 空指针防护（关键路径的 null 检查）
3. Tween 生命周期（创建→持有→销毁）
4. 内存管理（对象池使用、对象释放）
5. 信号管理（连接时机、断开时机）
6. 状态机完整性（状态转换覆盖）

## 输出要求
- 发现的问题录入 docs/issues/issue_log.md
- 每个问题标注严重级别（BLOCKED/HIGH/MEDIUM/LOW）
- 提供修复建议和代码示例
- 汇总审查报告

## 规范
请遵循 docs/ENGINEERING_GUIDE.md 的 Review 工作流。
```

---

## 使用建议

1. **首次会话**：使用模板 A（标准启动），确保 Codex 理解工程规范
2. **延续会话**：使用模板 B（快速启动），恢复上下文继续工作
3. **专项任务**：使用模板 C（专项启动），聚焦特定目标

### 最佳实践
- 每次会话开始时明确加载规范文档
- 保持 IssueLog 为单一真实来源（Single Source of Truth）
- 关闭会话前将所有发现的问题录入 IssueLog
- 在 IssueLog 中记录工单ID与问题的关联
- 每 5 个工单进行一次 Review 流程回顾
