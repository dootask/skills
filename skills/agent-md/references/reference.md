# AGENTS.md 参考资料

`SKILL.md` 用不到的深入机制、多 Agent 对照、数据和清单都在这里，按需查阅。内容综合各 Agent 规范、Anthropic 官方文档与社区实战；**官方原则是地基，社区数字是参考**。

## 目录
1. [多 Agent 加载机制速查](#1-多-agent-加载机制速查)
2. [通用加载特性与注入模型](#2-通用加载特性与注入模型)
3. [层级体系与加载顺序](#3-层级体系与加载顺序)
4. [Claude Code 专有机制（`@path` / `/init` / `/memory` / auto memory）](#4-claude-code-专有机制path--init--memory--auto-memory)
5. [长度阈值：各家数据与矛盾点](#5-长度阈值各家数据与矛盾点)
6. [完整反模式清单](#6-完整反模式清单)
7. [monorepo / 多包处理](#7-monorepo--多包处理)
8. [AGENTS.md vs Skills vs Rules vs Hooks](#8-agentsmd-vs-skills-vs-rules-vs-hooks)
9. [参考实例与权威来源](#9-参考实例与权威来源)

---

## 1. 多 Agent 加载机制速查

为什么以 **`AGENTS.md` 为实体主文件 + `CLAUDE.md -> AGENTS.md` 相对软链** 作为默认方案：

| Agent | 原生读取的项目文件 | 跨 Agent 兼容策略 |
|---|---|---|
| **Codex** | `AGENTS.md`（含层级目录发现、`~/.codex/AGENTS.md`） | 原生读 `AGENTS.md` |
| **Antigravity (`agy`)** | `AGENTS.md`、`GEMINI.md`、`.agents/rules/` | 原生读 `AGENTS.md` |
| **DeepSeek Harness (`dsh`)** | `AGENTS.md`（根目录启动基线 + 子目录按需注入，全局 `$DSH_HOME/AGENTS.md`） | 原生读 `AGENTS.md` |
| **Qoder / Qoder CN** | `AGENTS.md`（也兼容 `CLAUDE.md`） | 原生读 `AGENTS.md` |
| **Claude Code** | 仅认 `CLAUDE.md`（不原生读 `AGENTS.md`） | 通过 `CLAUDE.md -> AGENTS.md` 软链共用（不支持软链的环境降级为 `CLAUDE.md` 内写 `@AGENTS.md`） |
| **Gemini CLI** | 默认 `GEMINI.md`（支持在配置里设置 `contextFileName` 含 `AGENTS.md`） | 默认不建 `GEMINI.md` 保持根目录清爽；需要时再补软链 `GEMINI.md -> AGENTS.md` 或配置 `contextFileName` |

> 注意：建软链一律用**相对路径**（`ln -s AGENTS.md CLAUDE.md`），不要用绝对路径，否则换机器或容器路径变化后软链会断。

---

## 2. 通用加载特性与注入模型

- **每次会话开始全量加载，不论长短**；但越短遵从度越好（Anthropic memory 文档原文："loaded in full regardless of length, though shorter files produce better adherence"）。
- **它是上下文指令，而非不可违背的系统强制配置**——模型会尽量遵守，但对模糊或冲突的指令不保证严格执行。
- **是 context 而非强制护栏。** 要「无论如何都拦住某操作」，用 hook / CI / linter，别指望 `AGENTS.md`。
- **token 成本 = 每个请求都付。** 这正是要 < 200 行、把长参考材料挪去 skill 或 `docs/` 的原因。
- 在 Claude Code 中，块级 HTML 注释 `<!-- ... -->` 注入前会被剥掉不占 token（代码块内保留），但并非所有 Agent 都会剥离注释，跨 Agent 仓库慎在主文件里写大段注释。

---

## 3. 层级体系与加载顺序

各 Agent 普遍遵循 **从最广（全局/组织）到最具体（仓库根 → 当前子目录）** 的拼接顺序，越靠近当前工作目录的规则越靠后、优先级越高。

以最完整的层级模型（Claude Code 为例）参照：

| 级别 | 常见位置 | 说明 |
|---|---|---|
| Managed policy（组织级） | Linux `/etc/claude-code/CLAUDE.md`；macOS `/Library/Application Support/ClaudeCode/CLAUDE.md`；Windows `C:\Program Files\ClaudeCode\CLAUDE.md` | 最先加载，个人设置无法排除 |
| User（个人，跨所有项目） | `~/.claude/CLAUDE.md` / `~/.codex/AGENTS.md` / `~/.dsh/AGENTS.md` / `~/.gemini/config/` | 个人习惯、全局偏好 |
| Project（团队共享，入 git） | `./AGENTS.md`（及软链 `./CLAUDE.md`） | 本技能维护的主要对象 |
| Subdirectory（包级/目录级） | `./packages/<pkg>/AGENTS.md`（按需配软链） | 读到该子目录文件时懒加载，**兄弟目录互不加载** |

- **向上遍历 + 拼接（不是覆盖）**：从工作目录向仓库根（或文件系统根）逐级向上拼接，越靠近工作目录越靠后。
- **压缩后重注入**：例如 Claude Code 在 `/compact` 后项目根 `CLAUDE.md` 会从磁盘重新注入；子目录文件不会自动重注入，下次读到该目录文件时才重新加载。
- 大型 monorepo 在 Claude Code 中可用 settings 的 `claudeMdExcludes`（glob 匹配绝对路径）排除无关文件；但 managed policy 排不掉。

---

## 4. Claude Code 专有机制（`@path` / `/init` / `/memory` / auto memory）

以下机制属于 Claude Code 独有，写通用 `AGENTS.md` 时**不要假设其他 Agent 也支持**：

- **`@path` import 语法**：
  - 写法如 `@AGENTS.md`、`@docs/arch.md`；相对路径相对包含该 import 的文件，最大递归深度 4 跳。
  - **import 不省 token**：被引文件在启动时全量展开进上下文，拆 `@path` 只帮组织、不减上下文。
  - 首次遇到外部 import 会弹审批；跨 git worktree 共享个人指令可用 `@~/.claude/...`。
  - **跨 Agent 注意**：不要在共享的 `AGENTS.md` 里依赖 `@path` 自动展开（Codex / DeepSeek / Antigravity 不会展开 `@path`），只把它当作**不支持软链时的 `CLAUDE.md` 降级入口**（`CLAUDE.md` 里单写 `@AGENTS.md`）。
- **`/init`**：分析代码库生成起步版 `CLAUDE.md`，已存在时不覆盖而建议改进，可读取已有 `AGENTS.md` 等并入。纯自动生成不打磨是公认反模式，必须手工精修。
- **`/memory`**：列出当前会话加载的所有 `CLAUDE.md` / local / rules 文件，可开关 auto memory、直接编辑。
- **Auto memory**：存 `~/.claude/projects/<project>/memory/`，入口 `MEMORY.md` 只加载前 200 行或 25KB（topic 文件按需读）；`CLAUDE.md` 仍全量加载。让 Claude「记住某事」默认进 auto memory，要进仓库主文件需明确编辑 `AGENTS.md`。

---

## 5. 长度阈值：各家数据与矛盾点

| 阈值 | 出处 |
|---|---|
| < 200 行（**官方推荐上限**），> 200 行是警告信号 | Anthropic memory 文档 |
| < 60 行（HumanLayer 自己 root 文件的标杆） | HumanLayer |
| > 80 行开始被忽略 | abhishekray07 |
| < 300 行（目标，越短越好） | HumanLayer |
| ~250 行实践天花板，> 500 行必须拆 | redreamality |
| < ~800 词/汉字（非英文项目甜区） | redreamality |

**比行数更关键的是独立指令条数（distinct instructions）**：前沿模型约 150–200 条可保持合理一致，各 Agent 系统提示本身已占 ~50 条，**项目记忆文件超过 ~50 条独立指令就是警告线**。Anthropic 研究（Jaroslawicz et al. 2025）被多处引用：**指令遵从度随指令数线性衰减——指令翻倍，遵从减半**。

**矛盾点 / 注意：**
- 官方给的是「**target under 200 lines**」推荐目标（非硬上限）；其余行数阈值（60/80/250/300）均来自社区实测，别把社区数字当死规则。共识是「越短越好 + 按独立指令条数卡」。
- 「越短越好」**有下限**：redreamality 实测 3000 字符砍到 800 最优、砍到 400 会丢关键信息——是 U 形曲线，不是越短越好。

---

## 6. 完整反模式清单

- **当 linter 用** — 把风格规则（缩进/引号/import 顺序）写进去，应交给确定性工具。
- **文件太长 / 指令太多** — 低优先级指令被挤掉，整体被当可忽略背景。
- **重复 README / 代码能看出的** — 项目介绍、架构图、stack 描述、Getting Started 属于 README；代码里一致的模式模型自己会从上下文学。
- **过期 / 死指令** — 引用已不存在的目录/API/命令反而误导。配一次不管，三个月后 Agent 还在遵守失效规则。
- **矛盾指令** — 不同人陆续加进互斥规则（"用 interface" vs "用 type alias"），行为随机。
- **纯靠自动生成不打磨** — harness 杠杆率最高的点恰恰需要手工精修。
- **在共享 `AGENTS.md` 里依赖单平台专有语法** — 如滥用 `@大文件` import 或写死某家 CLI 工具名。
- **写「人格」指令（"你是资深工程师/be nice"）、硬编码凭证或过期 model ID。**
- **每条都标 IMPORTANT/MUST** — 强调通胀，等于没强调。
- **贴会过期的代码 snippet** — 用 `file:line` 指针代替。

---

## 7. monorepo / 多包处理

- **root `AGENTS.md` 放跨包全局约定**：各 app 是什么、shared 包干嘛、仓库级命令，给一张 mental map。
- **包级 `AGENTS.md` 放该包专属规则**（需要兼容 Claude Code 时同目录配 `CLAUDE.md -> AGENTS.md`），靠懒加载避免无关包污染上下文。
- 路径作用域规则（如 Claude Code 的 `.claude/rules/` 或 Antigravity 的 `.agents/rules/`）只在匹配路径时加载，可给 root `AGENTS.md` 减负，但注意其并非全平台通用。
- 每个 skill 或包级文件控制在 ≤ 500 行，超了再按目录拆。

---

## 8. AGENTS.md vs Skills vs Rules vs Hooks

| 机制 | 加载方式 | 适合放什么 |
|---|---|---|
| **`AGENTS.md`（+ `CLAUDE.md` 软链）** | 每会话全量，每请求付费 | 「永远该知道」的约定、build/测试命令、项目结构、「永不做 X」 |
| **Skill（`SKILL.md`）** | 默认只加载名称和 description，正文按需 | 偶尔才用的参考资料（API 文档、规范指南）、显式触发的工作流（部署、发版、提交） |
| **Rules（`.agents/rules/` / `.claude/rules/`）** | 每会话或匹配路径时加载 | 给 root `AGENTS.md` 减负的路径作用域规则 |
| **Hook / CI / Linter** | 确定性执行（非 prompt） | 必须 100% 生效的红线（「禁止改 `.env`」、格式/类型门禁）——prompt 是请求，确定性检查才是法律 |

判定口诀：
- Agent 应该**永远知道** → `AGENTS.md`。
- **偶尔才需要**的参考 / 多步流程 / 可显式触发的工作流 → skill。
- 同一份 playbook 第三次粘进对话 → 做成 skill。
- 规则必须**每次都强制** → hook / CI / linter。

---

## 9. 参考实例与权威来源

**优秀示例 / 模板：**
- https://agents.md/ — `AGENTS.md` 开放约定与跨工具生态说明
- https://github.com/josix/awesome-claude-md — 精选合集，带分析
- https://github.com/abhishekray07/claude-md-templates — 速查卡 + 三级层级模板
- https://github.com/MuhammadUsmanGM/claude-code-best-practices — 含 minimal / monorepo 范例

**官方文档：**
- https://code.claude.com/docs/en/memory
- https://code.claude.com/docs/en/best-practices
- https://code.claude.com/docs/en/features-overview

**社区深度文：**
- https://www.humanlayer.dev/blog/writing-a-good-claude-md
- https://www.humanlayer.dev/blog/stop-claude-from-ignoring-your-claude-md（条件块 `<important if="...">` 技巧）
- https://redreamality.com/blog/claude-md-agents-md-deep-dive/
- https://www.aicodex.to/articles/claude-md-maintenance（维护工作流）
