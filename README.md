# dootask/skills

DooTask 的编码 Agent 插件与技能集 —— 提供 DooTask 插件开发与日常编码协作所需的技能。同一套 `skills/` 同时支持 [Claude Code](#claude-code)、[Codex](#codex)、[Qoder / Qoder CN](#qoder--qoder-cn)、[Antigravity](#antigravity-agy)、[Gemini CLI](#gemini-cli) 以及 [DeepSeek Harness](#deepseek-harness-dsh-与通用目录安装) 等兼容 Agent Skills 规范的工具。

## 安装

所有技能均配置了 `disable-model-invocation: true`（以及 Codex 的 `allow_implicit_invocation: false`），默认为**显式调用**，不会被自动触发。

- **插件/扩展方式安装**（Claude Code / Codex / Qoder / Antigravity / Gemini CLI）：保留 `dootask` 命名空间，通过 `/dootask:<技能>` 或 `$dootask:<技能>` 调用。
- **技能目录方式安装**（DeepSeek Harness / `install.sh` / `npx skills`）：以扁平技能名调用（如 `/git-commit`、`/create-plugin`）。

### Claude Code

```text
/plugin marketplace add dootask/skills
/plugin install dootask@dootask-skills
```

装好后用 `/dootask:<技能>` 调用。

### Codex

本仓库包含 `.codex-plugin/plugin.json`，推荐通过 Codex 的插件市场安装，而不是直接软链整个 `skills/` 目录：

```bash
codex plugin marketplace add dootask/skills
codex plugin add dootask@dootask-skills
```

安装后重新启动 Codex 会话，通过 `/skills` 或输入 `$` 选择插件内的技能；也可以在 Codex 中运行 `/plugins`，从 `dootask-skills` 市场浏览和安装。

### Qoder / Qoder CN

Qoder CLI 原生兼容 `.claude-plugin/` 插件市场清单：

```bash
# Qoder 国际版
qodercli plugin marketplace add dootask/skills
qodercli plugin install dootask@dootask-skills

# Qoder 国内版
qoderclicn plugin marketplace add dootask/skills
qoderclicn plugin install dootask@dootask-skills
```

也可直接以技能形式安装：`qodercli skills install https://github.com/dootask/skills.git`（或 `qoderclicn skills install ...`）。

### Antigravity (`agy`)

本仓库包含 `.antigravity-plugin/plugin.json`，可克隆后通过本地插件安装：

```bash
git clone https://github.com/dootask/skills.git ~/dootask-skills
agy plugin install ~/dootask-skills
```

如果本机已在 Claude Code 或 Gemini CLI 安装过本插件，也可直接导入：

```bash
agy plugin import claude
```

或者使用仓库根目录的 `./install.sh antigravity` 软链到 `~/.gemini/config/skills/`。

### Gemini CLI

本仓库包含 `gemini-extension.json`，支持扩展整包安装与更新：

```bash
gemini extensions install https://github.com/dootask/skills
```

或仅安装技能：

```bash
gemini skills install https://github.com/dootask/skills.git
```

### DeepSeek Harness (`dsh`) 与通用目录安装

DeepSeek Harness 从 `~/.dsh/skills/<技能>/SKILL.md` 与 `~/.agents/skills/<技能>/SKILL.md` 发现技能（仅扫描一层子目录，不递归嵌套）。使用仓库自带的 `install.sh` 逐个软链技能即可，后续 `git pull` 自动同步更新：

```bash
git clone https://github.com/dootask/skills.git ~/dootask-skills
cd ~/dootask-skills

# 安装到 DeepSeek Harness（~/.dsh/skills/）
./install.sh deepseek

# 或安装到跨 Agent 共享目录（~/.agents/skills/，DeepSeek / Gemini CLI 等均会读取）
./install.sh agents
```

`install.sh` 还支持同时指定多个目标（`deepseek`、`agents`、`antigravity`、`gemini`、`qoder`、`qodercn`、`claude`、`codex`）、自定义路径（`--dir <path>`）、复制模式（`--copy`）、预览（`--dry-run`）与卸载（`--uninstall`），运行 `./install.sh --help` 查看全部选项。

也可以通过开放生态 CLI 安装：

```bash
npx skills add dootask/skills
```

> 建议同一 Agent 只选一种安装方式（优先原生插件/扩展），避免与目录软链重复注册。

## 技能

| 技能 | 说明 |
|---|---|
| **`dootask:create-plugin`** | 从零创建一个 DooTask 插件：脚手架 + 最小可跑示例，并通过 `doo` CLI 闭环到本地构建镜像、上传本机应用商店、安装验证。 |
| **`dootask:release-plugin`** | 发布 DooTask 单插件新版本：判定仓库结构（扁平型 / 占位型）、更新中英双语 CHANGELOG、就绪版本目录，推 tag 触发 GitHub Action 发布到 Docker Hub 与 DooTask 应用商店。 |
| **`dootask:agent-md`** | 创建或优化任意仓库的 `AGENTS.md`（并软链 `CLAUDE.md` 兼容 Claude Code），内置官方与社区最佳实践。 |
| **`dootask:git-commit`** | 分析当前工作区，生成 Conventional Commits 提交信息，并按自然语言要求预览、提交或推送。 |

## 仓库结构

扁平布局——**仓库根即 `dootask` 插件本身**：

```text
.claude-plugin/
├── marketplace.json    # 市场清单（供 Claude Code / Qoder 插件市场添加）
└── plugin.json         # Claude Code / Qoder 插件清单（skills/ 自动发现，无需逐个列出）
.codex-plugin/
└── plugin.json         # Codex 插件清单（"skills": "./skills/"）
.antigravity-plugin/
└── plugin.json         # Antigravity (agy) 插件清单
gemini-extension.json   # Gemini CLI 扩展清单
install.sh              # 通用技能目录安装/卸载脚本（适配 DeepSeek Harness 等）
AGENTS.md               # 仓库上下文主文件（Codex / Antigravity / DeepSeek / Qoder 原生读取）
CLAUDE.md -> AGENTS.md  # 兼容 Claude Code 的相对软链
skills/                 # 四个技能，各一目录（含 agents/openai.yaml 显式调用策略）
├── create-plugin/
├── release-plugin/
├── agent-md/
└── git-commit/
LICENSE                 # MIT
```

## 两个身份

- **可分发插件 / 扩展源**：他人按上方「安装」接入本仓库即可装 `dootask` 插件或技能，对外更新靠 `git push`。
- **本地开发**：`marketplace.json` 的 `source` 指向 `./`，本仓库既是市场也是插件；改动后可用 `claude plugin validate .`、`qodercli plugin validate .`、`agy plugin validate .` 校验。

## 维护

```bash
git add -A && git commit -m "..." && git push
```
