# @dootask/tools 速查（插件 ↔ 主程序交互）

官方工具库，前端 npm 包 + 后端 Go/Node/Python SDK。当前前端版本约 `1.2.7`（以 npm 实际为准）。源码用代表词 `ref:tools` 指代（前端在 `src/`，后端在 `server/go`、`server/python`、`server/node`，另有 `example/` 示例）；本地路径与获取方式（本地优先，缺失则 `git clone --depth=1 https://github.com/dootask/tools`）见 `references/samples.md`。

## 一个包，两侧：前端（浏览器）≠ 后端（服务端）

`@dootask/tools` 同一个 npm 包里含**两套互不通用**的东西，**按代码跑在哪决定用哪侧，别混用**：

- **前端 / 浏览器侧** —— `import { appReady, getUserInfo, ... } from "@dootask/tools"`：微前端桥，拿主程序注入的用户/主题/语言、开对话框、选人等。**依赖 `window`**，在 Next.js / TanStack Start 等 SSR 框架里**必须客户端动态 `import()`（或 client-only）**，否则 SSR 阶段触碰 `window` 直接崩。
- **后端 / 服务端侧** —— Node：`import { DooTaskClient } from "@dootask/tools"`（同包，另一入口）；以用户 token 调主程序 HTTP API，默认 `server: "http://nginx"`。其它语言：Go `github.com/dootask/tools/server/go`、Python `pip install dootask-tools`（`from dootask import DooTaskClient`）。

判断：浏览器组件里 → 前端侧；route handler / server function / 后端进程里 → 后端侧。参照 `ref:crm` 的 `lib/dootask.ts`（前端，动态 import）与 `lib/dootask-server.ts`（服务端，DooTaskClient）。

## 前端

安装与引入：

```bash
npm install @dootask/tools --save
```

```ts
import {
  appReady, getUserInfo, getUserId, getUserToken,
  getThemeName, getLanguageName, getSystemInfo, getBaseUrl,
  requestAPI, selectUsers,
  modalSuccess, modalError, modalConfirm, messageSuccess, messageError,
  closeApp, backApp, interceptBack,
  openWindow, openTabWindow, openDialog,
  setCapsuleConfig, addMenuClickListener, getSafeArea, isMicroApp,
  UnsupportedError,
} from "@dootask/tools"
```

最小握手（这就是「最小可跑示例」的核心——装上能看到当前用户名即证明打通）：

```ts
async function boot() {
  try {
    await appReady()                    // 必须先等主应用就绪
    const user = await getUserInfo()    // { userid, nickname, email, userimg, identity, ... }
    document.body.innerText = `Hello, ${user.nickname}`
  } catch (e) {
    if (e instanceof UnsupportedError) {
      // 不在 DooTask 微前端环境（比如直接浏览器打开），降级处理
      document.body.innerText = "请在 DooTask 内打开本应用"
    } else {
      throw e
    }
  }
}
boot()
```

调用自己的后端接口：菜单 url 里带了 `{user_token}`，前端从 URL query 取出传给后端；或用 `requestAPI` 调主程序接口。query 参数名自定但**前后端要一致**——真实样板 crm 用 `?theme=&lang=&user_id=&user_token=`（见 `references/config-yml.md` 的 menu_items 示例），前端就读 `user_token`/`user_id`。

要点：所有方法返回 Promise；环境检测类 `isMicroApp()`/`isElectron()` 返回 boolean 不抛异常；`openWindow` 类仅特定客户端有效。

**生产级模式（参照 asset-hub）**：用一个 Bridge 组件（如 `components/providers/DooTaskBridge.tsx`）在应用最外层 `await appReady()` 一次，把用户/主题/语言放进 context 供全局用；用户上下文走菜单 url 的标准参数 `?theme={system_theme}&lang={system_lang}&user_id={user_id}&user_token={user_token}`；脱离宿主（直接浏览器打开）捕获 `UnsupportedError` 自动降级。后端接口鉴权常用「前端把 user_id/token 放进请求头（如 `x-user-id`），服务端读取」的简单方式。

## 右上角胶囊

插件装进主程序弹窗后，右上角会浮一个主程序的「胶囊」条（默认「更多」+「关闭」）盖在页面上。**前端布局别占右上角**，否则被盖住、点击被挡。需要时 `setCapsuleConfig(config)` 调整（按 appid 持久缓存）：

| 字段 | 类型 | 默认 | 说明 |
| --- | --- | --- | --- |
| `visible` | `boolean` | `true` | 显隐（自己页面已有导航/关闭时可关） |
| `top` / `right` | `number` | `10` | 距顶/右像素 |
| `more_menus` | `Array<{label, value}>` | — | 往「更多」加自定义项 |

自定义项的点击用 `addMenuClickListener(cb)` 收，`cb` 参数即被点项的 `value`，返回注销函数（卸载时调用）。仅微前端环境有效，非宿主环境会抛 `UnsupportedError`。

## 移动端安全距离

移动 App 端屏幕顶部（状态栏/刘海）、底部（Home 指示条）会占位，菜单 `immersive: true`（沉浸式）时尤甚；桌面/Web 无此问题。`getSafeArea()` 返回 `{ top, bottom }`（像素，桌面为 `0`）。

**别用 CSS `env(safe-area-inset-*)`**——插件是主程序 WebView 里的嵌套 iframe，`env()` 取不到可靠 inset（主程序自身也用 JS 数值）。跟随主程序：`appReady` 后用 `getSafeArea()` 的 px 让顶/底布局让位（写到 `<html>` 的 CSS 变量供全局消费最省事）。握手取一次，旋转后未必更新。移动沉浸式下右上角胶囊也需在布局上留一条避让带（见「右上角胶囊」）。

## 后端 SDK

三种语言能力一致：默认连主程序 `http://nginx`，用前端传来的用户 token 鉴权，可查用户、发消息、操作项目/任务/对话等。

**Go** —— `go get github.com/dootask/tools/server/go`

```go
import dootask "github.com/dootask/tools/server/go"

client := dootask.NewClient(token, dootask.WithServer("http://nginx"))
user, err := client.GetUserInfo()
```

**Node** —— `import { DooTaskClient } from "@dootask/tools"`

```ts
const client = new DooTaskClient({ token, server: "http://nginx", timeoutMs: 10_000 })
const user = await client.getUserInfo()
```

**Python** —— `pip install dootask-tools`

```python
from dootask import DooTaskClient
client = DooTaskClient(token=token, server="http://nginx")
user = client.get_user_info()
```

常用方法（各语言命名风格不同，能力一致）：`getUserInfo` / `sendMessage` / `sendMessageToUser` / `createProject` / `createTask` / `updateTask` / `getTaskList` / `createGroup` / `getDialogList`。

鉴权流：前端 `getUserToken()` 或菜单 url 的 `{user_token}` → 传到后端 → 后端用该 token 构造 SDK client → 以该用户身份调主程序。生产环境主程序地址用服务名 `http://nginx`，无需显式配置。

### 设置菜单角标（setAppBadge）

给指定用户在某个菜单上设数字角标或红点，配合 `config.yml` 的 `menu_items.key` / `badge_clear_on_open` 用（角标语义见 `references/config-yml.md` 的「菜单角标」）。角标按 **(应用, 菜单, 用户)** per-user 维度，插件未打开也生效（后端推送 + 用户登录初始同步）。

**这是应用级操作、不是用户身份操作**，鉴权走**应用密钥**而非用户 token：每个已安装应用注入两个内置环境变量——`APP_ID`（应用 ID）与 `APP_SECRET`（**每应用独立**的密钥，区别于全局共享的 `APP_KEY`），后端用它们构造 client 即可。底层是 `POST api/apps/badge/set`（应用密钥鉴权），用 SDK 封装好的方法即可，无需手拼请求。

三端命名按各自风格，签名一致——给 `userid`（用户 ID，可传数组批量设置）在某菜单设角标：

```ts
// Node —— appid/secret 缺省取环境变量 APP_ID / APP_SECRET（插件容器内置），也可显式传入
const app = new DooTaskClient({ token: "", server: "http://nginx" })
await app.setAppBadge(userid, { count: 5, menuKey: "approve" })  // 数字角标
await app.setAppBadge(userid, { dot: true })                      // 红点（menuKey 省略 = 应用第一个菜单）
await app.setAppBadge(userid, { count: 0, dot: false })           // 清除（count=0 且 dot=false）
```

```go
client.SetAppBadge(userid, dootask.AppBadgeOptions{Count: 5, MenuKey: "approve"})
```

```python
client.set_app_badge(userid, count=5, menu_key="approve")
```

参数：`count`（数字角标）/ `dot`（红点）/ `menuKey`（菜单标识，对应 `menu_items.key`，**留空 = 应用第一个菜单**）。**清除语义**：`count=0` 且 `dot=false` 即清除该角标。

何时由插件主动调：`badge_clear_on_open: false`（计数语义，如审批中心）的菜单，角标真值归插件——业务变化后（新审批进来、审批人批完）插件重算待办数并 `setAppBadge` 下推。`badge_clear_on_open: true`（未读语义）的菜单打开即被主程序自动清零，插件通常只在有新内容时推一次。
