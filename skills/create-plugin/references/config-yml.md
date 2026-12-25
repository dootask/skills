# config.yml 速查（应用协议 v2 / 主程序 >= 1.11.0）

## 目录

- [顶层 config.yml（只放元数据）](#顶层-configyml只放元数据)
- [版本目录 config.yml（功能配置）](#版本目录-configyml功能配置)
  - [fields（安装参数）](#fields安装参数)
  - [permissions 与 service_permissions（接口权限）](#permissions-与-service_permissions接口权限)
  - [menu_items（窗口入口）](#menu_items窗口入口)
  - [origins（外部打开应用的域名白名单）](#origins外部打开应用的域名白名单)
  - [hooks（生命周期脚本）](#hooks生命周期脚本)
  - [require_version / conflict_version / require_apps / conflict_apps / upgrade_notice](#require_version--conflict_version--require_apps--conflict_apps--upgrade_notice)
  - [openapi / knowledge_base（接入主程序 AI）](#openapi--knowledge_base接入主程序-ai)
  - [extensions（仅官方应用）](#extensions仅官方应用)
- [docker-compose.yml 内置变量与容器注入](#docker-composeyml-内置变量与容器注入)

---

DooTask 插件有两层 `config.yml`：顶层（应用元数据）和版本目录（功能配置）。版本目录里的同名键会**覆盖**顶层。

> 仅适用协议 v2（主程序 `>= 1.11.0`）：勿用 1.x 的 `type`/`url_type`/`immersive`/`capsule.visible`/`{user_token}`/`{user_id}`。

## 顶层 config.yml（只放元数据）

```yaml
name:                       # 必需，支持多语言
  en: Plugin Name
  zh: 插件名称
description:                # 必需
  en: One-line description
  zh: 一句话描述
author: DooTask
website: https://www.dootask.com/
github: https://github.com/...     # 可选
document: https://...              # 可选
tags:                              # 可选，分类
  - 审批
```

`name`/`description` 也可写成单值字符串，但推荐多语言对象。一般**不要**把 `fields`/`menu_items`/`permissions`/`hooks` 放顶层——放版本目录（随版本走）；**例外**：纯配置型插件（如 `ref:mysql-expose-port`）没有版本 `config.yml` 时，`fields` 直接放顶层、版本目录只留 `docker-compose.yml`。

## 版本目录 config.yml（功能配置）

```yaml
fields:               # 安装时让管理员填的参数，注入为环境变量
permissions:          # 应用令牌（dta_）能调用的主程序接口
service_permissions:  # 后台服务令牌（dts_）无人值守能调用的主程序接口
menu_items:           # 窗口入口
origins:              # 外部打开（external: true）的应用页面域名白名单
hooks:                # 生命周期脚本
require_version:      # 主程序版本要求（新版协议必填 ">= 1.11.0"）
conflict_version:     # 冲突的已装版本
require_apps:         # 依赖的其他应用
conflict_apps:        # 冲突的其他应用
upgrade_notice:       # 仅版本目录生效：升级到此版本前的弹框提示
openapi:              # 后端 OpenAPI 规范（启用 doo app call）
knowledge_base:       # 产品内 AI 助手知识库目录
```

### fields（安装参数）

```yaml
fields:
  - name: PORT                 # 环境变量名，docker-compose 里用 ${PORT}
    label:
      en: Port
      zh: 端口
    placeholder:               # 可选
      en: Service Port
      zh: 服务端口
    description:               # 可选
      en: Ensure this port is open
      zh: 请确保端口已开放
    type: number               # number | text | password | select | user_select | switch
    required: true             # 可选，默认 false
    default: 3306              # 默认值
    options:                   # 仅 select：
      - label: { en: Docker, zh: Docker }
        value: docker
```

`default` 支持随机生成语法（适合密钥）：
- `$random:N` —— N 位随机字母数字（如 `$random:48`）
- `$random:N:hex` / `:alpha` / `:num` —— 指定字符集
- `$uuid` —— UUID v4

`type: user_select` 让管理员选 DooTask 用户，值为逗号分隔的用户 ID 列表（常用于「指定管理员」或配合 `visible_to: "${FIELD_NAME}"`）；`type: switch` 为布尔开关，值为 `true`/`false`。

### permissions 与 service_permissions（接口权限）

```yaml
# 应用令牌（代表当前登录用户）能调用的主程序接口，安装与升级时会展示给管理员
permissions:
  - project/lists
  - project/task/add
  - dialog/group/*

# 后台服务令牌（无人值守后台任务，不代表具体用户）能调用的主程序接口
service_permissions:
  - system/setting/aibot
```

- **路径格式**：主程序接口路径，**不带 `api/` 前缀**（对照主程序 `routes/api-map.md`），允许用 `*` 通配一段（如 `dialog/group/*`）。
- **默认放行**：`users/info`、`users/basic` 对应用令牌默认放行，无需写进 `permissions`。
- **越权报错**：调用未声明接口时，主程序返回 `ret: -4030`，SDK 抛出 `DooTaskError`（`code: "permission_denied"`）。
- **后台服务令牌（`service_permissions`）**：仅当应用需在无用户在线时定时同步或处理回调才声明；后端用 `DOOTASK_APP_ID` + `APP_SECRET` 调 `POST api/apps/service_token` 换取 2 小时有效期的 `dts_` 令牌，只能调用已声明且主程序显式准入的接口（升级或卸载后作废）。

### menu_items（窗口入口）

每一项是一个窗口入口，按「意图模型」声明，由各端（桌面/移动网页/Electron/App）按各自习惯呈现：

```yaml
menu_items:
  - key: home                  # 必填！应用内唯一，发布后不能改
    location: application      # 可选：application | application/admin | main/menu；省略则不进任何菜单
    label:
      en: My App
      zh: 我的应用
    icon: ./icon.png           # 可选，缺省用应用 logo
    url: "apps/<appid>/?theme={system_theme}&lang={system_lang}"
    presentation: page         # 可选：page（默认，整页）| window（桌面浮动窗口，移动端一律整页）
    chrome: immersive          # 可选：default（默认，主程序标题栏）| immersive（自画顶栏，主程序只叠胶囊）
    popout: true               # 可选，默认 true；是否允许弹出成新标签/独立窗口
    external: false            # 可选，默认 false；true 为外部打开（需配 origins 才能用 SDK）
    background:                # 可选；标题栏、内容区底色与加载底色，可为单色或 {light, dark}
      light: "#F2F3F5"
      dark: "#0F0F11"
    visible_to: all            # 可选：all（默认）| admin | "1,2,3" | "${FIELD_NAME}"
    badge_clear_on_open: true  # 可选，默认 true（未读语义）；计数语义设 false
    # window:                  # 仅 presentation: window 时有效
    #   width: 420             # 默认 420
    #   height: 640            # 默认 640
    #   mask: false            # 默认 false；true 时独占覆盖
    #   mask_closable: false   # 默认 false；仅 mask: true 生效
    #   draggable: true        # 默认 true；false 时始终居中
    #   resizable: true        # 默认 true
    # capsule:                 # 可选
    #   more_menus:            # 胶囊「···」追加菜单项，点击触发 onCapsuleMenu(value)
    #     - label: { zh: 帮助, en: Help }
    #       value: help
    #       visible_to: all    # 可选
    #   position:              # 仅 chrome: immersive，按场景改胶囊默认位置（px，top 不含安全区）
    #     mobile: { top: 7, right: 12 }
    #     page: { top: 37, right: 32 }
    #     window: { top: 9, right: 9 }
```

要点：
- **`key` 必填且不可改**：决定网页整页路由 `/manage/apps/:appid/:key`、记住打开方式/窗口大小、角标定位以及 `openApp(appid, key)` 引用。
- **`location` 可选**：省略时不进任何菜单，只能由 `openApp`、消息链接或主程序入口带参打开（如详情页）；离开即关、不保活、不进「已打开的应用」。
- **`visible_to` 的 `${字段名}` 必须加引号**：`visible_to: "${ADMIN_IDS}"`。不加引号时若字段为空会被 YAML 当成缺省而变成所有人可见；加引号为空时谁都看不到。
- **`url` 占位符**：支持 `{system_lang}`、`{system_theme}`、`{system_base_url}` 以及 `{字段名}`（如 `{PORT}`）；用户身份统一通过 `@dootask/tools` 的 `getAppToken()` / `getUserInfo()` 获取，不放 URL。
- **窗口保活**：由主程序按呈现方式统一管理保活与销毁，应用无需配置。
- **消息卡片跳应用与入口复用**：机器人消息触发打开应用使用 `data-app-id` / `data-app-key` / `data-app-query`；详情页尽量复用主入口带 query 参数直达（返回可顺畅回列表，消费完 query 后用 `history.replaceState` 清理对应参数以免刷新重复弹回旧详情），少开碎片化详情窗口。

#### 菜单角标（key + badge_clear_on_open）

角标按 **(应用, 菜单, 用户)** 维度逐人记录，由后端推送（插件未打开也生效，登录时初始同步）；后端调用见 `references/tools.md` 的 `setAppBadge`。

- `key`：对应 SDK 的 `menuKey`；省略 `menuKey` 时默认作用于应用的第一个菜单。
- `badge_clear_on_open`：布尔，**默认 `true`**——
  - `true`（**未读语义**，默认）：用户打开该菜单时主程序**自动清零**。适合通知/提醒类场景。
  - `false`（**计数语义**）：打开**不自动清零**，角标真值归插件——业务变化后由插件重算并调 `setAppBadge` 下推。适合审批中心、待办计数等场景。

### origins（外部打开应用的域名白名单）

仅 `external: true` 的应用需要：

```yaml
origins:
  - https://app.example.com
```

浏览器打开外部入口时，主程序会自动追加 `dootask_launch` 和 `dootask_origin`（应用不用手写），SDK 凭 `launch_code` 经主程序 `/bridge` 换取应用令牌与桥接令牌；主程序会校验打开地址的 origin 必须在此白名单内。

### hooks（生命周期脚本）

```yaml
hooks:
  install: install.sh               # 等价于 install.after
  upgrade:
    before: upgrade_before.sh
    after: upgrade_after.sh
  uninstall:
    before:
      cmd: |
        if [ "$DELETE_DATA" = "true" ]; then
          curl -sS -m 30 -X POST "http://<appid>:3000/api/clear" || true
        fi
      timeout: 120                  # 秒，默认 300
  user_onboard: user_onboard.sh     # 系统新增用户
  user_offboard: user_offboard.sh   # 系统用户离职/删除
  user_update: user_update.sh       # 系统用户信息变更
  app_install: on_app_change.sh     # 任一应用被安装时的广播（fire-and-forget）
  app_update: '@app_install'        # @<事件名> 复用另一事件同阶段的命令（不可成环）
  app_uninstall: '@app_install'
```

可用环境变量：
- 通用：`APP_ID`、`APP_NAME`、`ACTION`、`PHASE`、`MAIN_VERSION`
- 卸载：`DELETE_DATA=true|false`；升级：`PREV_VERSION`
- 操作者（仅 `install`/`upgrade`/`uninstall`）：`ACTOR_ID`、`ACTOR_EMAIL`、`ACTOR_NAME`、`ACTOR_ROLE`
- 用户事件：`USER_ID`、`USER_EMAIL`、`USER_NAME`、`USER_ROLE`、`USER_TEL`、`USER_PROFESSION`、`USER_BIRTHDAY`、`USER_ADDRESS`、`USER_INTRODUCTION`、`USER_DEPARTMENTS`（JSON 数组）、`USER_EVENT`、`USER_CHANGED_FIELDS`
- 应用广播事件：`EVENT_APP_ID`（被操作的应用 ID；`APP_ID` 仍是订阅方自身）、`INSTALLED_APPS`（已安装应用清单 JSON）

hook 的 `cmd` 由普通 shell 执行，环境变量直接写 `$VAR`；`$$` 转义是 `docker-compose.yml` 专属，别用在 hook 里。

### require_version / conflict_version / require_apps / conflict_apps / upgrade_notice

```yaml
require_version:
  version: ">= 1.11.0"           # 新版协议（v2 + 应用令牌）最低要求 1.11.0
  reason:
    en: Requires the new app window and app token support
    zh: 需要主程序的新版应用窗口和应用令牌

conflict_version:                # 已装版本冲突，升级前需先卸载
  version: "<= 0.1.0"
  reason: { en: "...", zh: "..." }

require_apps:                    # 依赖应用（纯拦截，不自动安装）
  - appid: ai
    version: ">= 0.7.0"
    reason: { en: "...", zh: "..." }

conflict_apps:                   # 冲突应用（对称生效）
  - appid: other-app
    reason: { en: "...", zh: "..." }

# 仅在版本目录 config.yml 生效（根目录不读取、不继承）：跨版本升级时自动汇总所有跨越版本的提示弹框确认
upgrade_notice:                  # 可选，支持字符串或多语言（纯文本保留换行，不支持 Markdown）
  en: "0.2.0 changes the data format. Back up before upgrading."
  zh: "0.2.0 调整了数据格式，升级前请先备份数据。"
```

`upgrade_notice` 只起提醒不阻断（全新安装、同版重装不显示）；发布后续无不兼容改动的版本时记得移除，避免旧提示继续带到新版本。

### openapi / knowledge_base（接入主程序 AI）

适合接入 AI 的插件建议默认带上（顶层或版本目录均可，版本目录覆盖，不声明则不启用）：

```yaml
# 有后端接口就声明：用户/AI 可 `doo app call <appid> <指令>` 调你的接口
openapi:
  file: ./openapi.yaml           # 也可直接写字符串 openapi: ./openapi.yaml，或仅写 {service, port, path}
  service: <appid>
  port: 3000

# 面向用户的应用就带上：随包发布，装了「AI 助手」后自动并入检索、卸载自动移除
knowledge_base: ./ai-kb          # 结构 <语言>/<类型>/<功能>/*.md，每个 .md 带 frontmatter
```

- `openapi`：调用时主程序自动带上当前用户在本应用的 **`Authorization: Bearer <应用令牌>`** 以及 `X-Doo-User-Id/Email/Name/Role` 头，后端与前端共用同一套 Bearer 应用令牌鉴权；指令名取 `operationId`（可用 `x-doo-cli-name` 改名、`x-doo-cli: false` 隐藏）；`query`/`path`/扁平请求体顶层字段自动转成 `K=V` 参数，复杂体用 `--data '<json>'`。
- `openapi` 路径与端口：`doo app call` 直接请求容器内部地址（不经主 nginx），因此 `openapi.yaml` 里的 `paths` 必须与**容器内实际监听路径**一致——Next.js / TanStack Start 等用 `basePath` 接管前缀的应用写 `/apps/<appid>/api/...`（如 `ref:crm`），nginx 剥前缀、容器内监听根路径的写 `/api/...`；compose 未写 `ports`/`expose` 时需在 `openapi.port` 显式指定容器端口（如 `3000`）。
- `knowledge_base`：chunk `id` 须全局唯一（建议加应用名前缀，如 `<appid>.start.howto`）；写作规范与主程序 `resources/ai-kb/` 一致（见其 `_schema/` 与 `README.md`）。

### extensions（仅官方应用）

主程序协议 v2 支持扩展声明（`extensions.entry` + `contributes` 挂载点，如 `task.detail.block`、`message.card` 等）与结构化消息卡片（`api/apps/card/send|update`）。扩展目前**仅对官方应用开放**，普通社区插件无需配置；详见 `ref:appstore-docs` 或主程序 `docs/microapp-window/contract.md`。

## docker-compose.yml 内置变量与容器注入

**Compose 模板变量**（安装时展开）：

| 变量 | 说明 |
| --- | --- |
| `${APP_VERSION}` | 当前安装版本号（= 版本目录名），镜像 tag 用它（历史别名 `${PLUGIN_VERSION}` 仍兼容） |
| `${APP_ID}` / `${APP_SECRET}` | 应用 ID / 应用独立密钥（区别于主程序全局 `APP_KEY`） |
| `${APP_BASE_PATH}` / `${APP_VERSION_PATH}` / `${APP_CONFIG_PATH}` | 应用目录（`../`） / 版本目录（`./`） / 应用配置目录 |
| `${ROOT_PATH}` / `${DOCKER_PATH}` / `${PUBLIC_PATH}` | 主程序工作目录 / docker 目录 / public 目录 |
| `${DB_HOST}` `${DB_PORT}` `${DB_DATABASE}` `${DB_USERNAME}` `${DB_PASSWORD}` `${DB_PREFIX}` | 主程序数据库连接 |
| `${TIMEZONE}` | 主程序时区 |
| `${字段名}` | `fields` 里定义的字段值 |

**容器自动注入的环境变量**（无需在 compose 中声明即可在容器内直接读取）：`DOOTASK_APPSTORE=true`、`DOOTASK_APP_ID`、`DOOTASK_APP_VERSION`、`APP_SECRET`。

容器间网络：主程序后端服务名 `service`，主 nginx 服务名 `nginx`。变量插值遵循 docker compose 规范：`${VAR:-默认}`、`${VAR:?报错}`、字面量 `$` 写 `$$`。可在版本目录放 `.env` 提供默认值。
