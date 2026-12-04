# dootask-skills

DooTask 的多 Agent 插件与技能仓库（支持 Claude Code / Codex / Qoder / Antigravity / Gemini CLI / DeepSeek Harness）。**本仓库根即 `dootask` 插件本身**（扁平布局）。

## 结构约定（改动时务必守住）

- `.claude-plugin/marketplace.json` —— 市场清单（Claude Code / Qoder 共用），单插件 `dootask`，`source` 为 `"./"`（仓库根就是插件）。
- `.claude-plugin/plugin.json` —— Claude Code / Qoder 插件清单。**不要**写 `skills` 数组：`skills/` 目录会被自动发现，列出反而冗余/重复注册。
- `.codex-plugin/plugin.json` —— Codex 插件清单，需显式 `"skills": "./skills/"`。
- `.antigravity-plugin/plugin.json` —— Antigravity (`agy`) 原生插件清单，自动发现 `skills/`。
- `gemini-extension.json` —— Gemini CLI 扩展清单。**不要**配置 `contextFileName`，也不要在仓库根新增 `GEMINI.md`，避免把本仓库维护说明注入用户的其他工作区。
- **版本号同步**：改版本号或 `name`/`description` 时，上述四份清单（`.claude-plugin/plugin.json`、`.codex-plugin/plugin.json`、`.antigravity-plugin/plugin.json`、`gemini-extension.json`）一起改。
- `install.sh` —— 面向 DeepSeek Harness 等目录发现型 Agent 的逐技能软链/复制脚本；必须把每个 `skills/<name>` 挂到目标根目录一层，不能软链整个 `skills/`。
- `AGENTS.md` + `CLAUDE.md` —— `AGENTS.md` 是仓库上下文实体主文件（Codex / Antigravity / DeepSeek / Qoder 原生读取），`CLAUDE.md` 是指向 `AGENTS.md` 的相对软链（兼容 Claude Code）。**别把 `CLAUDE.md` 改成真实文件**，保持软链以免内容分叉。
- `skills/<name>/SKILL.md` —— 每个技能一目录，内部用 `references/`（按需文档）、`scripts/`（可执行）、`assets/`（模板）分层。各 Agent 共用同一套，正文不写平台专有工具名；Codex UI 元数据与调用策略放在 `agents/openai.yaml`。
- 四个技能全部保留 `disable-model-invocation: true`（Claude Code / Qoder / Antigravity / DeepSeek Harness 均原生识别为仅用户显式调用），并全部配 `agents/openai.yaml` 的 `policy.allow_implicit_invocation: false`（Codex 显式调用策略），带副作用的技能须在正文声明安全边界。

## SKILL.md 规范要点

- frontmatter：`name`（小写+连字符 `^[a-z0-9]+(?:-[a-z0-9]+)*$`，≤64 字符，禁含 `claude`/`anthropic`）、`description`（≤500 字符以兼顾 DeepSeek Harness 默认目录上限，且 ≤1024 字符）。
- 正文 < 500 行；超 100 行的 reference 文件顶部加目录；引用从 SKILL.md 只下钻一层。
- 路径一律正斜杠。

## 维护

- 仅在用户要求时 commit / push；不主动建分支，在当前分支提交。
- 校验：`claude plugin validate .` / `qodercli plugin validate .` / `agy plugin validate .`；脚本改动用 `bash -n install.sh` 并隔离 `HOME` 实测。
