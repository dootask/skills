# 应用 UI 与主程序对齐规范

## 目录

- [1. 颜色、透明画布与深浅色](#1-颜色透明画布与深浅色)
- [2. 胶囊、安全区与弹层避让（沉浸式必备）](#2-胶囊安全区与弹层避让沉浸式必备)
- [3. 窄屏（< 768px）结构与控件风格](#3-窄屏-768px结构与控件风格)
- [4. 抽屉、返回栈与离开保活](#4-抽屉返回栈与离开保活)
- [5. 端到端自查清单](#5-端到端自查清单)

---

本规范提炼自主程序与全量官方插件（应用商店、CRM、审批、OKR、KPI、资产、工资条、AI 中心、搜索、MCP）的界面统一标准，目标是让插件打开后与 DooTask 主程序融为一体（参考实现：`ref:crm`、`ref:approve`、`ref:dootask` 的 `resources/web/src/styles/tokens.css`）。

## 1. 颜色、透明画布与深浅色

- **主题与语言跟随**：URL 带 `?theme={system_theme}&lang={system_lang}` 作为首帧初始值防闪烁；握手后用 `getTheme()`/`onThemeChange()` 与 `getLanguage()`/`onLanguageChange()` 实时同步。宿主内打开的页面通常无需在顶栏重复放手动语言切换按钮。
- **`body` 透明、`html` 设 `color-scheme`**：
  - `body` 背景透明，透出主程序画布（或由 `menu_items.background` 控制）；
  - 切换主题时同步设置 `document.documentElement.style.colorScheme = dark ? "dark" : "light"`，否则深色模式下 iframe 会垫一层白底、原生滚动条也是亮的。
- **只用主题 token（别写死色值、别堆 `dark:` 变体）**：
  - 主色采用 DooTask 主题绿（对照主程序 `resources/web/src/styles/tokens.css` 的浅/深两套 token），**不要留 shadcn 默认黑/白主色**；
  - 页面与抽屉底色取画布色（浅 `#F2F3F5` / 深 `#0F0F11`），优先靠**填充色块**分层，去掉卡片套卡片与厚重边框投影。
- **悬停仅限可悬停设备**：悬停样式限制在 `@media (hover: hover)`，避免手机触屏点击后残留悬停态。

## 2. 胶囊、安全区与弹层避让（沉浸式必备）

`chrome: immersive` 时主程序在右上角叠胶囊（「··· / ×」）。**不要写死像素避让**，统一在握手后把 SDK 返回值写成 CSS 变量（含 `--overlay-top`）：

```ts
const CAPSULE_GAP = 12
let safeTop = 0
let safeBottom = 0
let capsuleBottom = 0

function syncOverlayTop() {
  const top = Math.max(safeTop, capsuleBottom)
  document.documentElement.style.setProperty("--overlay-top", `${top}px`)
}

function applyCapsule(rect: { top: number; right: number; width: number; height: number }) {
  const style = document.documentElement.style
  if (rect.width > 0) {
    style.setProperty("--capsule-top", `${rect.top}px`)       // 已含顶部安全区
    style.setProperty("--capsule-height", `${rect.height}px`)
    style.setProperty("--capsule-right", `${rect.right}px`)
    style.setProperty("--capsule-inset", `${rect.right + rect.width + CAPSULE_GAP}px`)
    capsuleBottom = rect.top + rect.height
  } else {
    for (const k of ["--capsule-top", "--capsule-height", "--capsule-right", "--capsule-inset"]) {
      style.removeProperty(k) // 独立打开无胶囊时移除，回退样式默认值
    }
    capsuleBottom = 0
  }
  syncOverlayTop()
}

function applySafeArea(area: { top: number; bottom: number }) {
  safeTop = Math.max(0, area.top)
  safeBottom = Math.max(0, area.bottom)
  const style = document.documentElement.style
  style.setProperty("--safe-area-top", `${safeTop}px`)
  style.setProperty("--safe-area-bottom", `${safeBottom}px`)
  syncOverlayTop()
}

/** 传给 Radix / Floating UI Select、DropdownMenu、Popover 的 collisionPadding */
export function overlayCollisionPadding() {
  return { top: Math.max(safeTop, capsuleBottom) + 8, bottom: safeBottom + 8, left: 8, right: 8 }
}
```

握手时调用 `getCapsuleRect()` / `getSafeArea()` 并注册 `onCapsuleChange()` / `onSafeAreaChange()`：

- **顶栏与胶囊同一条中线**：顶栏上边距用 `--capsule-top`、行高用 `--capsule-height`，右侧让出 `--capsule-inset`；顶栏默认保持透明、无独立底色与底边框，直接融入主画布（有特殊视觉分层需要除外）；若行内按钮高度明显超过 `--capsule-height`（如移动端沿用了 40px 触屏按钮高度），会把整行向下撑偏中线——常规做法是顶栏/抽屉标题行按钮适配 `--capsule-height`，若设计需要更高顶栏则相应调整上下留白或配合 `capsule.position` / `setCapsulePosition()` 保持中线一致；
- **居中弹窗避让胶囊与安全区**：在 `[--overlay-top, 100dvh - --safe-area-bottom]` 区域内居中并限高 `max-h-[calc(100dvh-2rem-var(--overlay-top)-var(--safe-area-bottom))]`，超出在弹窗内滚动（绝不被刘海/胶囊盖住）；
- **下拉/Popover/菜单避让**：统一传 `collisionPadding={overlayCollisionPadding()}`，避免弹出层顶到胶囊或沉到 Home 条后面；
- **底部留白**：滚动容器底部预留 `--safe-area-bottom`，**不要用 CSS `env(safe-area-inset-*)`**；
- **宽屏侧边抽屉（可选）**：打开右侧抽屉时可用 `setCapsulePosition({ top, right })` 把胶囊移到抽屉标题行，关闭时传 `null` 复位（先用 `isSupported("setCapsulePosition")` 判断）。

## 3. 窄屏（< 768px）结构与控件风格

- **标题只出现一处**：手机端只在顶栏显示当前页名（子页左侧放返回箭头），删掉页面正文里重复的大标题和副标题；电脑端标题与主要操作放同一行；顶栏**不重复画当前用户头像**（主程序侧栏已有）。
- **宽屏表格、窄屏卡片**：宽屏数据表在窄屏（`< 768px`）一律转为**色块卡片**（标题 + 状态 + 关键元信息 + 「⋯」操作菜单），不横向滚动，骨架屏同步两套结构。
- **筛选区**：桌面一行放得下就一行，手机收成「筛选」按钮（标注已生效条件数、应用后自动收起）；有已生效筛选时才显示「重置」。
- **输入与选择框**：桌面高 `32px`、圆角 `8px`、浅灰填充底，悬停浅主色描边、聚焦主色描边；触屏高 `40px`、圆角 `10px`、字号 `16px`（防止 iOS 自动缩放）。下拉选择优先用自定义组件（如 Radix `Select`）替代浏览器原生 `<select>`，以便统一深浅色、箭头样式并通过 `Portal + collisionPadding` 避让胶囊与安全区（Radix `Select.Item` 不接受空串 `value`，空筛选态用哨兵值映射）。
- **搜索框与筛选控件**：宽屏 `32px` 胶囊形、放在胶囊左侧；窄屏 `40px`、圆角 `10px`、换到标题下一行；页签/分类用分段切换或简洁下划线；状态筛选用胶囊按钮。
- **用户交互**：负责人/发起人等显示姓名与头像，点击调 `openUserCard(userid)`。

## 4. 抽屉、返回栈与离开保活

- **抽屉关闭按钮在标题左侧**：窄屏用返回箭头，宽屏用 `✕`（把右上角留给胶囊）；宽屏表单标签在左、窄屏标签在上；主提交按钮固定在滚动区底部并避让底部安全区。
- **宿主弹窗优先**：轻提示、提示框、纯确认框、带复选框确认框、简单输入框优先走 `@dootask/tools` 3.3.0 的 `toast.*` / `dialog.*`（脱离宿主再降级本地组件）；复杂表单才用应用内抽屉/弹窗。
- **集中式返回栈（推荐 `connectBackLayers` 模式）**：不要在每个弹窗里散落手写返回拦截，也绝不借 `onBeforeClose` 拦返回。建一个全局返回管理模块（参照 `ref:crm` 的 `src/src/lib/back-intercept.ts`）：
  - 自动侦测页面打开中的 Radix/vaul 弹层（弹窗、抽屉、下拉、Popover），有弹层时按返回/Esc 关最上层；
  - 子页面/自定义浮层通过 `pushBackLayer(close, escape)` 入栈（子页传 `escape: false`，使电脑 Esc 只关弹层不退子页）；
  - 仅在有层时登记 `onNativeBack`，全部关完自动注销。
- **未保存提示**：仅在表单有未保存改动时登记 `onBeforeClose(() => "有未保存的修改")`，保存或清空后注销。
- **离开再回来保活**：切走或点胶囊 `×` 时 iframe 被隐藏保活；实测切走再切回，确认 UI 库的抽屉/弹窗不会因 `blur` / `visibilitychange` 被误关。
- **对外公开页的 `iframe` 嵌入模式（有免登录公开页时按需适用）**：支持 `?embed=1`（收紧外边距，**最外层容器与 `body` 均设为透明**以透出外部宿主页底色）、`?hideHeader=1`、`?theme=`/`?lang=` 且公开页间跳转透传这些参数；在 `iframe` 内用 `ResizeObserver` 向父页发 `postMessage` 同步高度（如 `{ type: 'dootask:<appid>:resize', height }`）避免双滚动条，分享弹窗可附一键复制 `<iframe>` 代码（若指定了 `theme=dark|light`，生成的 `<iframe>` 行内 `style` 同步带上对应 `color-scheme`，避免与宿主页 `color-scheme` 不一致时浏览器强制垫不透明底色）。

## 5. 端到端自查清单

1. **双主题**：浅色 + 深色下无白底闪烁、无写死色值、无 shadcn 默认黑白主色残留；
2. **双宽度**：宽屏（`1280px`）与窄屏（`390px`）下顶栏不与胶囊重叠，标题只出现一处，表格在窄屏已转色块卡片；
3. **弹层与安全区**：模拟非零 `safeArea`（顶/底）时，居中弹窗、下拉选择、Popover 与底部按钮均不被刘海、胶囊或 Home 条遮挡；
4. **保活与返回**：打开抽屉 → 切走再回来抽屉仍在 → 返回/Esc 逐层关闭弹层，关闭完后再返回才离开应用。
