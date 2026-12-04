# 应用 UI 与主程序对齐规范

## 目录

- [1. 颜色、透明画布与深浅色](#1-颜色透明画布与深浅色)
- [2. 胶囊与安全区对齐（沉浸式必备）](#2-胶囊与安全区对齐沉浸式必备)
- [3. 控件与卡片风格](#3-控件与卡片风格)
- [4. 抽屉、表单与离开保活](#4-抽屉表单与离开保活)
- [5. 端到端自查清单](#5-端到端自查清单)

---

本规范提炼自主程序与官方应用（应用商店、CRM、审批等）的界面统一标准，目标是让插件打开后与 DooTask 主程序融为一体，不显突兀（参考实现：`ref:crm`、`ref:dootask` 的 `resources/web/src/styles/tokens.css` 与 `docs/microapp-window/ui-checklist.md`）。

## 1. 颜色、透明画布与深浅色

- **主题跟随**：URL 带 `?theme={system_theme}&lang={system_lang}` 作为首帧初始值防闪烁；握手后用 `getTheme()` + `onThemeChange()` 实时同步。
- **`body` 透明、`html` 设 `color-scheme`**：
  - `body` 背景透明，透出主程序画布（或由 `menu_items.background` 控制）；
  - 切换主题时同步设置 `document.documentElement.style.colorScheme = dark ? "dark" : "light"`，否则深色模式下 iframe 会垫一层白底、原生滚动条也是亮的。
- **对齐主程序色板（别留 shadcn 默认黑/白主色）**：
  - 主色采用 DooTask 主题绿（对照主程序 `resources/web/src/styles/tokens.css` 的浅/深两套 token）；
  - 页面与抽屉底色取画布色（浅 `#F2F3F5` / 深 `#0F0F11`），优先靠**填充色块**分层，少用硬边框与重阴影。

## 2. 胶囊与安全区对齐（沉浸式必备）

`chrome: immersive` 时主程序不在顶部画标题栏，而是在页面右上角叠一个胶囊（「··· / ×」）。**不要写死像素避让**，统一在握手后把 SDK 返回值写成 CSS 变量：

```ts
const CAPSULE_GAP = 12

function applyCapsule(rect: { top: number; right: number; width: number; height: number }) {
  const style = document.documentElement.style
  if (rect.width > 0) {
    style.setProperty("--capsule-top", `${rect.top}px`)       // 已含顶部安全区
    style.setProperty("--capsule-height", `${rect.height}px`)
    style.setProperty("--capsule-right", `${rect.right}px`)
    style.setProperty("--capsule-inset", `${rect.right + rect.width + CAPSULE_GAP}px`)
  } else {
    for (const k of ["--capsule-top", "--capsule-height", "--capsule-right", "--capsule-inset"]) {
      style.removeProperty(k) // 独立打开无胶囊时移除，回退样式默认值
    }
  }
}

function applySafeArea(area: { top: number; bottom: number }) {
  const style = document.documentElement.style
  style.setProperty("--safe-area-top", `${Math.max(0, area.top)}px`)
  style.setProperty("--safe-area-bottom", `${Math.max(0, area.bottom)}px`)
}
```

握手时调用 `getCapsuleRect()` / `getSafeArea()` 并注册 `onCapsuleChange()` / `onSafeAreaChange()`（换打开方式、转屏、安全区变化都会实时推送）：

- **顶栏与胶囊同一条中线**：顶栏上边距用 `--capsule-top`、行高用 `--capsule-height`，右侧留出 `--capsule-inset`；
- **窄屏对齐**：内容左右边距取 `--capsule-right`，视觉边缘与胶囊齐平；搜索框放标题下一行；
- **宽屏对齐**：搜索框/操作区放在胶囊左侧，不压胶囊；
- **底部留白**：滚动容器底部预留 `--safe-area-bottom`（移动端主程序让应用铺满到底边，由应用自行避让 Home 条）；**不要用 CSS `env(safe-area-inset-*)`**；
- **宽屏侧边抽屉（可选）**：打开右侧抽屉时可用 `setCapsulePosition({ top, right })` 把胶囊移到抽屉标题行，关闭时传 `null` 复位（先用 `isSupported("setCapsulePosition")` 判断）。

## 3. 控件与卡片风格

- **输入与选择框**：桌面高 `32px`、圆角 `8px`、浅灰填充底，悬停浅主色描边、聚焦主色描边；触屏高 `40px`、圆角 `10px`、字号 `16px`（防止 iOS 自动缩放）。
- **搜索框**：宽屏 `32px` 胶囊形；窄屏 `40px`、圆角 `10px`。
- **分类与筛选**：页签/分类用分段切换或简洁下划线；状态筛选用胶囊按钮。
- **卡片与骨架屏**：靠色块分层而非厚重边框；骨架屏与真实卡片结构一致。

## 4. 抽屉、表单与离开保活

- **抽屉关闭按钮在标题左侧**：窄屏用返回箭头，宽屏用 `✕`（把右上角留给胶囊）。
- **表单响应式**：宽屏标签在左、窄屏标签在上；主提交按钮固定在滚动区底部并避让底部安全区。
- **返回与关闭拦截**：
  - 打开抽屉、弹窗、详情子页时登记 `onNativeBack(({ source }) => ...)`，关掉后注销（可按 `source === "escape"` 仅关闭弹层而不退路由）；
  - 有未保存表单时登记 `onBeforeClose(() => "有未保存的修改")`，保存或清空后注销。
- **离开再回来保活**：用户切走或点胶囊 `×` 时，主程序会将应用 iframe 隐藏保活。部分 UI 库（如 Headless UI / Radix）在窗口 `blur` 或 iframe `visibilitychange` 隐藏时可能误关闭抽屉/弹窗——实测切走再切回，确保正在编辑的抽屉和确认框不被误关。

## 5. 端到端自查清单

1. **双主题**：浅色 + 深色下无白底闪烁、无硬编码死色、无 shadcn 默认黑白主色残留；
2. **双宽度**：宽屏（如 `1280px`）与窄屏（如 `390px`）下顶栏均不与胶囊重叠，文字居中对齐；
3. **安全区**：模拟非零 `safeArea`（顶/底）时顶栏与底部按钮均不被遮挡；
4. **保活与返回**：打开抽屉 → 切走再回来抽屉仍在 → 按返回键/Esc 先关抽屉，再返回才离开应用。
