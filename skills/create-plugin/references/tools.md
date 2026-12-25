# @dootask/tools 3.x 速查（协议 v2 · 插件 ↔ 主程序交互）

## 目录

- [一个包，两侧：前端（浏览器）≠ 后端（服务端）](#一个包两侧前端浏览器-后端服务端)
- [前端侧（浏览器 / 窗口 / External）](#前端侧浏览器--窗口--external)
  - [最小握手与后端鉴权示例](#最小握手与后端鉴权示例)
  - [环境与状态](#环境与状态)
  - [身份与主程序接口](#身份与主程序接口)
  - [界面反馈与选择器](#界面反馈与选择器)
  - [操作主程序](#操作主程序)
  - [窗口、返回、离开与关闭](#窗口返回离开与关闭)
  - [胶囊与安全距离](#胶囊与安全距离)
  - [错误处理（DooTaskError）](#错误处理dootaskerror)
- [后端侧（Go / Node / Python SDK）](#后端侧go--node--python-sdk)
  - [校验用户与以用户身份调用主程序](#校验用户与以用户身份调用主程序)
  - [设置菜单角标（setAppBadge）](#设置菜单角标setappbadge)
  - [后台服务令牌（无人值守调用）](#后台服务令牌无人值守调用)

---

官方工具库，前端 npm 包 + 后端 Go/Node/Python SDK，统一版本号发布（当前 `3.3.0`，协议版本 **2**，主程序要求 `>= 1.11.0`）。源码用代表词 `ref:tools` 指代（前端在 `src/`，后端在 `server/go`、`server/python`、`server/node`，另有 `example/` 示例）；本地路径与获取方式见 `references/samples.md`。

> 仅适用 `@dootask/tools` 3.x（协议 v2）：勿用 1.x 的 `appReady`/`UnsupportedError`/`getUserToken`/`requestAPI`/`message*`/`modal*`/`setCapsuleConfig`。

## 一个包，两侧：前端（浏览器）≠ 后端（服务端）

`@dootask/tools` 同一个 npm 包里含**两套互不通用**的入口，**按代码跑在哪决定用哪侧**：

- **前端 / 浏览器侧** —— `import { ready, isHosted, getAppToken, getUserInfo, ... } from "@dootask/tools"`：通过宿主通道（`frame` / `electron` / `app` / `bridge`）拿用户、应用令牌、主题、语言、安全区、胶囊位置，调弹窗/选人/操作主程序。**依赖 `window`**，在 Next.js / TanStack Start 等 SSR 框架里**必须客户端动态 `import()`（或 client-only）**，否则 SSR 阶段触碰 `window` 会崩。
- **后端 / 服务端侧** —— Node：`import { DooTaskClient } from "@dootask/tools"`（同包导出）；Go：`github.com/dootask/tools/server/go`；Python：`pip install dootask-tools`（`from dootask import DooTaskClient`）。默认连主程序 `http://nginx`，遇到 `dta_`（应用令牌）或 `dtp_`（个人访问令牌）自动用 `Authorization: Bearer` 发送。

参照 `ref:crm` 的 `src/src/lib/dootask.ts`（前端动态 import + 主题/安全区/胶囊同步）与 `src/src/lib/dootask-server.ts`（服务端 `DooTaskClient` + 令牌校验缓存）。

## 前端侧（浏览器 / 窗口 / External）

安装：

```bash
npm install "@dootask/tools@^3.3.0"
```

### 最小握手与后端鉴权示例

前端在应用最外层握手一次；调自己的后端时**每次调用 `await getAppToken()`** 放 `Authorization: Bearer`（SDK 会在离过期不到 10 分钟时自动续期，应用不用自己缓存令牌）：

```ts
import {
  ready,
  getUserInfo,
  getAppToken,
  getTheme,
  onThemeChange,
  DooTaskError,
} from "@dootask/tools"

async function boot() {
  try {
    await ready() // 等握手完成；不在 DooTask 中抛 DooTaskError(code: "unsupported")
    const [user, theme] = await Promise.all([getUserInfo(), getTheme()])
    applyTheme(theme)
    onThemeChange(applyTheme)

    // 调用自己后端：使用应用令牌 Bearer（不放 URL，也不靠前端传 x-user-id 自报身份）
    const token = await getAppToken()
    const res = await fetch("/apps/<appid>/api/ping", {
      headers: { Authorization: `Bearer ${token}` },
    })
    console.log("Hello,", user.nickname, await res.json())
  } catch (e) {
    if (e instanceof DooTaskError && e.code === "unsupported") {
      // 脱离 DooTask 直接浏览器打开，优雅降级
      return
    }
    throw e
  }
}
```

也可以先用 `await isHosted()`（返回 `Promise<boolean>`，不抛错）判断是否运行在 DooTask 内。

### 环境与状态

| 接口 | 说明 |
| --- | --- |
| `ready()` | 等握手完成，返回 `Env`；不在 DooTask 内抛 `unsupported`，协议不匹配抛 `version_mismatch` |
| `isHosted()` | 是否在 DooTask 内运行，返回 `Promise<boolean>`，不抛错 |
| `getEnv()` | `{ channel, platform, presentation, mobile, protocol }`（`channel`: `frame` / `inline` / `electron` / `app` / `bridge`） |
| `capabilities()` / `isSupported(name)` | 查询当前主程序版本与通道是否支持某接口（新接口建议先用 `isSupported` 探测） |
| `getSystemInfo()` | `{ version, title, baseUrl }` |
| `getTheme()` / `onThemeChange(cb)` | `'light' \| 'dark'`；`on*` 返回注销函数 |
| `getLanguage()` / `getLanguageList()` / `onLanguageChange(cb)` | 当前语言与切换监听 |
| `getSafeArea()` / `onSafeAreaChange(cb)` | `{ top, bottom }`（px，桌面为 0；非沉浸式顶部在主程序标题栏下，`top` 为 0） |

### 身份与主程序接口

| 接口 | 说明 |
| --- | --- |
| `getAppToken()` | 返回应用令牌字符串（`dta_...`，2 小时有效，SDK 自动续期）；给应用调自己后端用 |
| `getUserInfo()` | 当前用户信息 `{ userid, nickname, email, userimg, identity, ... }` |
| `fetchUsers(ids)` | 批量查用户基本信息 |
| `request(path, { method, data, headers })` | 调主程序接口（路径不带 `api/`），受 `permissions` 约束，解包返回 `data`；未授权抛 `permission_denied` |

### 界面反馈与选择器

**宿主优先原则**：在 DooTask 宿主内，**轻提示（toast）、提示框、纯确认框、带复选框确认框（`dialog.confirmCheck`）、简单输入框（`dialog.input`）应统一优先调用本节 SDK 接口**（与主程序风格完全一致且不被 iframe 裁剪），仅在脱离宿主（`standalone`）时降级到本地 toast/modal 组件；复杂表单才用应用内抽屉/弹窗。传入的文案需由应用自行完成国际化翻译。

| 接口 | 说明 |
| --- | --- |
| `toast.success / error / warning / info(text)` | 轻提示 |
| `dialog.alert / info / success / warning / error(options)` | 提示弹窗；`options`: `{ title, content, okText, cancelText, okType, width }`，`okType`: `'primary' \| 'danger' \| 'warning'`，`content` 支持 `\n` 换行 |
| `dialog.confirm(options)` | 确认弹窗，返回 `Promise<boolean>` |
| `dialog.confirmCheck(options)` | 带复选框的确认弹窗（需 `checkbox: { label, tip?, checked?, danger? }`），返回 `{ confirmed, checked }`（取消时 `checked` 恒为 `false`） |
| `dialog.input(options)` | 输入弹窗（支持 `value`/`placeholder`/`multiline`/`maxlength`/`numeric`/`okType`），确定返回字符串，取消返回 `null` |
| `selectUsers(options)` | 选人/选群器（`selected`/`locked`/`disabled`/`max`/`projectId`/`dialogId`/`includeGroups`/`onlyGroups`/`beforeSubmit` 等），返回 `{ users, groups }`；取消抛 `cancelled` |
| `selectImage(options)` | 打开主程序图片空间选图或上传（`width`/`height`/`crop`），返回 `{ url, path }`；取消抛 `cancelled` |
| `previewImage(urls, index)` | 打开主程序图片查看器 |
| `download(url)` | 下载文件；**URL 中不可带应用令牌**，需要鉴权的导出/附件由应用后端签发短时下载链接 |

### 操作主程序

| 接口 | 说明 |
| --- | --- |
| `openTask(id)` / `addTask(params?)` | 打开任务或预填新建任务（`{ projectId?, columnId?, name?, content?, times?, owner? }`） |
| `openDialog(id)` / `openDialogWithUser(userid)` / `createGroup(userids)` | 打开会话或建群 |
| `openUserCard(userid)` | 打开用户资料卡片（App 里是原生页） |
| `startMeeting(params?)` / `joinMeeting()` | 发起或加入会议 |
| `openSearch(keyword?)` | 打开主程序全局搜索 |
| `openAI(params?)` | 打开 AI 助手（`{ prompt?, send? }`） |
| `openApp(appid, key, query?)` | 打开某个应用的指定入口 |

### 窗口、返回、离开与关闭

所有端统一为三种语义，别混淆：
- **离开**（胶囊 ×、桌面切页面、点遮罩）：转到后台保活，**不问 `onBeforeClose`**、不受 `onNativeBack` 拦。
- **返回**（iOS 侧滑、Android 返回键/手势、浏览器返回、桌面 Esc）：有登记 `onNativeBack` 时触发最后登记的回调（后进先出），否则视为离开（桌面整页按 Esc 未登记时无动作）。
- **关闭**（胶囊菜单「关闭应用」、侧栏 ×、独立窗口关闭）：询问 `onBeforeClose`，返回 `false` 或提示字符串时主程序弹确认框。

| 接口 | 说明 |
| --- | --- |
| `close()` | 应用主动关闭自己（不问 `onBeforeClose`） |
| `onBeforeClose(cb)` | 登记关闭前询问；`cb` 可异步，返回 `false` 或提示字符串拦截，返回取消函数（只管关闭，**不拿它拦返回**）。注意：后台应用超过 5 个需回收最早应用时，主程序**也会静默调用 `cb`**，此时返回拦截不弹确认框、直接保留在后台——因此 `cb` 里不要自己弹 UI 或执行破坏性清理 |
| `onNativeBack(cb, options?)` | 登记返回拦截；`cb` 收到 `{ source: "escape" \| "back" }`，可区分桌面 Esc（只关弹层）与移动返回；`options.indicator`（默认 `true`）控制侧滑指示器；返回取消函数。**推荐用单一全局返回层模块集中接管**（自动侦测 Radix/vaul 打开弹层 + `pushBackLayer(close, escape)` 子页栈，参照 `ref:crm` 的 `src/src/lib/back-intercept.ts`），不要在各弹窗里散落手写拦截 |
| `popout()` | 弹出成新标签或独立窗口（要求 `popout: true`） |
| `openWindow(url, options?)` | 开外部窗口（Electron 为独立窗口，其他端为新标签） |
| `getPresentation()` / `onPresentationChange(cb)` | 当前呈现方式 `'page' \| 'window'` |

### 胶囊与安全距离

- `getCapsuleRect()` / `onCapsuleChange(cb)`：返回 `{ top, right, width, height }`（`top` **已含安全区**；非沉浸式时全为 `0`）。沉浸式应用据此写入 CSS 变量，让顶栏与胶囊同一条中线、右侧让开胶囊（完整做法见 `references/ui-alignment.md`）。
- `setCapsulePosition(position | null)`：沉浸式下临时移动胶囊（如宽屏打开侧边抽屉时移到抽屉标题行），传 `null` 恢复默认；换呈现/转屏/重载自动恢复。
- `setCapsuleMenus(menus)` / `onCapsuleMenu(cb)`：动态修改胶囊「···」里的菜单项并监听点击（`value`）。
- `getSafeArea()` / `onSafeAreaChange(cb)`：**不要用 CSS `env(safe-area-inset-*)`**（嵌套 iframe 中不可靠），用 `getSafeArea()` + `onSafeAreaChange()` 同步到 CSS 变量给顶底布局让位。

### 错误处理（DooTaskError）

所有失败统一抛 `DooTaskError`，按 `err.code` 判断：
`unsupported`（环境/接口不支持）、`cancelled`（用户取消选人等）、`permission_denied`（未在 `permissions` 声明）、`api_error`（主程序接口失败，`data` 为 `{ ret, msg, data }`）、`invalid_args`、`timeout`、`version_mismatch`、`auth_failed`（令牌或 `launch_code` 失效）。

## 后端侧（Go / Node / Python SDK）

### 校验用户与以用户身份调用主程序

后端从 `Authorization: Bearer <应用令牌>` 提取令牌（前端请求与 `doo app call` 都是同一格式），构造 `DooTaskClient` 调 `getUserInfo()` 反查真实用户（可按令牌做 60 秒短缓存；**严禁信任前端自报的 `x-user-id` 等头**）：

**Node** —— `import { DooTaskClient } from "@dootask/tools"`

```ts
const client = new DooTaskClient({ token, server: "http://nginx", timeoutMs: 10_000 })
const user = await client.getUserInfo()
```

**Go** —— `go get github.com/dootask/tools/server/go`

```go
import dootask "github.com/dootask/tools/server/go"

client := dootask.NewClient(token, dootask.WithServer("http://nginx"))
user, err := client.GetUserInfo()
```

**Python** —— `pip install dootask-tools`

```python
from dootask import DooTaskClient
client = DooTaskClient(token=token, server="http://nginx")
user = client.get_user_info()
```

注意：
- 应用令牌只能调用 `permissions` 中声明过的主程序接口（`users/info` 和 `users/basic` 默认放行）。
- `DooTaskClient.get/post` 底层直接拼接 `server + path`，路径需带 `/api/` 前缀（如 `/api/project/lists`），与前端 `request()` 和 `config.yml` `permissions`（不带 `api/`）不同；漏写 `/api/` 会拼出无效主机报 502。
- 后端 `DooTaskClient` 对 `dta_` / `dtp_` 自动使用 `Authorization: Bearer`；对历史机器人/用户登录 token 仍兼容 `Token` 头。
- 生产环境主程序地址用容器网络服务名 `http://nginx`（可通过 `DOOTASK_SERVER` 覆盖以便本地调试）。
- **头像地址归一化**：服务端经 `http://nginx` 反查到的 `userimg` 常含内部地址前缀或 `{{RemoteURL}}` 占位，返回前端前剥成同域 `/...` 路径（公网地址保留），避免 iframe 内裂图（参照 `ref:crm` 的 `normalizeAvatar`）。

### 设置菜单角标（setAppBadge）

应用级操作（不代表具体用户），使用每应用独立密钥 `APP_SECRET` 与应用 ID 鉴权（底层 `POST api/apps/badge/set`）。

容器启动时应用商店自动注入环境变量 `DOOTASK_APP_ID` 和 `APP_SECRET`。注意 SDK 默认读环境变量 `APP_ID` 和 `APP_SECRET`——构造客户端时**显式传 `appid: process.env.DOOTASK_APP_ID`**，或在 `docker-compose.yml` 的 `environment` 中映射 `APP_ID: "${APP_ID}"`。

```ts
// Node
const app = new DooTaskClient({
  token: "",
  server: "http://nginx",
  appid: process.env.DOOTASK_APP_ID || process.env.APP_ID,
  secret: process.env.APP_SECRET,
})
await app.setAppBadge(userid, { count: 5, menuKey: "home" })  // 数字角标
await app.setAppBadge(userid, { dot: true })                   // 红点（menuKey 省略 = 第一个菜单）
await app.setAppBadge(userid, { count: 0, dot: false })        // 清除（每次调用整体覆盖）
```

```go
// Go
app := dootask.NewClient("", dootask.WithServer("http://nginx"),
    dootask.WithApp(os.Getenv("DOOTASK_APP_ID"), os.Getenv("APP_SECRET")))
err := app.SetAppBadge(userid, dootask.AppBadgeOptions{Count: 5, MenuKey: "home"})
```

```python
# Python
app = DooTaskClient(
    token="",
    server="http://nginx",
    appid=os.environ.get("DOOTASK_APP_ID") or os.environ.get("APP_ID", ""),
    secret=os.environ.get("APP_SECRET", ""),
)
app.set_app_badge(userid, count=5, menu_key="home")
```

### 后台服务令牌（无人值守调用）

当后端需要在无用户在线时定时同步或处理回调：
1. 在 `config.yml` 声明 `service_permissions`（如 `system/setting/aibot`）；
2. 用内置 `DOOTASK_APP_ID` 与 `APP_SECRET` 调 `POST http://nginx/api/apps/service_token`（请求体 `{ appid, secret }`），换取 2 小时有效的 `dts_` 后台服务令牌；
3. 调用主程序接口时放请求头 `Authorization: Bearer <dts_...>`（不冒充任何用户身份；升级或卸载应用后旧令牌自动作废）。**注意**：当前三端 `DooTaskClient`（Node/Go/Python）仅对 `dta_`/`dtp_` 自动走 Bearer 头，暂未识别 `dts_`；持 `dts_` 调主程序接口请直接用 HTTP 客户端带 `Authorization: Bearer` 头发送。
