# 四种插件形态

## 目录

- [形态 A：前后端自建镜像型（默认 JS/TS 单进程全栈）](#形态-a前后端自建镜像型最常见默认走-jsts-单进程全栈)
  - [扁平布局目录](#扁平布局目录)
  - [basePath 一致性铁律](#basepath-一致性铁律最容易踩的坑)
  - [src/Dockerfile](#srcdockerfile多阶段参照-asset-hub)
  - [docker-compose.yml](#docker-composeyml)
  - [nginx.conf](#nginxconfnext-basepath-模式最简单)
  - [DooTask 集成（协议 v2）](#dootask-集成协议-v2)
  - [变体（TanStack Start / Go / Python）](#变体)
- [形态 B：代理 + 上游官方镜像型](#形态-b代理--上游官方镜像型)
- [形态 C：纯前端静态型](#形态-c纯前端静态型)
- [形态 D：纯配置 / 外部打开型](#形态-d纯配置--外部打开型不写代码或独立站点)

---

每种形态给出：目录结构（**扁平布局**：项目根目录就是 `<appid>/`）、`docker-compose.yml`、`nginx.conf`、构建方式、参照样板。新建项目统一用扁平布局；个别现成项目（asset-hub/kpi/memos）用 `dootask-plugin/` 子目录包裹包内容，那是其历史布局，**照抄它们的 Dockerfile/basePath/nginx/集成写法，但目录落到扁平布局**。

路径里的 `<appid>`、`<版本>` 按实际替换。生成前务必对照参照样板**最新版本目录**的真实文件校准。下文样板用**带 `ref:` 前缀的代表词**指代，其本地路径与获取方式统一见 `references/samples.md`。

**默认技术栈（全 JS/TS）**：前端从 **Next.js** 或 **TanStack Start** 二选一（运行时问用户），都配 **shadcn/ui + Tailwind**（颜色与布局对齐主程序，见 `references/ui-alignment.md`）；**后端不单开**——用框架自带的服务端路由（Next.js 的 `app/api/**/route.ts`、TanStack Start 的 server routes / Nitro），单进程单端口（3000）同时托管页面 + API。两个权威全栈样板：
- `ref:crm`（**TanStack Start**，**扁平布局，与本技能 1:1**，首选对照）
- `ref:asset-hub`（**Next.js**，`docs/rules/` 与 `CLAUDE.md` 是权威规范）

---

## 形态 A：前后端自建镜像型（最常见，默认走 JS/TS 单进程全栈）

有自己的前端页面 + 后端接口，打成一个 `dootask/<appid>` 镜像。**以 Next.js 单进程全栈为例**（与 TanStack Start 平级，运行时让用户二选一；TanStack 写法见下方变体）：`app/api/**/route.ts` 即后端，一个 `next start` 进程同端口托管页面与 API，不用 Express/Koa、不用双进程。

### 扁平布局目录

```
<appid>/
├── config.yml                 # 仅元数据
├── logo.svg
├── README.md / README_zh.md
├── AGENTS.md                  # 项目记忆（CLAUDE.md -> AGENTS.md 软链，不进商店包）
├── .build.yml                 # image: dootask/<appid> / context: src / dockerfile: src/Dockerfile
├── src/                       # Next.js 工程（页面 + app/api 后端 + Dockerfile）
│   ├── Dockerfile
│   ├── package.json           # next / react / @dootask/tools@^3.3.0 / shadcn 等
│   ├── next.config.ts         # basePath: '/apps/<appid>'
│   ├── app/
│   │   ├── [locale]/...        # 页面（可选 i18n）
│   │   └── api/**/route.ts     # 后端接口（Authorization: Bearer <应用令牌>）
│   ├── components/  lib/  ...
│   └── ...                      # SQLite 等数据走运行时卷，不进镜像
└── <版本>/                    # 如 0.1.0
    ├── config.yml             # fields / permissions / menu_items / require_version(>=1.11.0) / openapi / knowledge_base
    ├── openapi.yaml           # 后端接口规范（可选，推荐有后端即带上）
    ├── ai-kb/                 # AI 助手知识库（可选）
    ├── docker-compose.yml
    ├── nginx.conf
    ├── CHANGELOG.md
    └── CHANGELOG_zh.md
```

### basePath 一致性铁律（最容易踩的坑）

页面与 API 都挂在 `/apps/<appid>` 前缀下，下面**四处必须完全一致**，否则静态资源/路由 404：
- `next.config.ts` 的 `basePath: '/apps/<appid>'`
- nginx 的 `location /apps/<appid>/`
- 版本目录 `config.yml` 里 `menu_items.url`：`apps/<appid>/?theme={system_theme}&lang={system_lang}`
- 前端内部链接交给框架自动加前缀，别手写裸路径

```ts
// src/next.config.ts
import type { NextConfig } from "next";
const nextConfig: NextConfig = { basePath: "/apps/<appid>" };
export default nextConfig;
```

### src/Dockerfile（多阶段，参照 asset-hub）

```dockerfile
# syntax=docker/dockerfile:1
FROM node:20 AS builder
WORKDIR /app
RUN corepack enable pnpm
COPY package.json pnpm-lock.yaml ./
RUN pnpm install --frozen-lockfile
COPY . .
ENV NEXT_TELEMETRY_DISABLED=1
RUN pnpm build

FROM node:20-slim AS runner
WORKDIR /app
ENV NODE_ENV=production PORT=3000 NEXT_TELEMETRY_DISABLED=1
COPY --from=builder /app/.next ./.next
COPY --from=builder /app/public ./public
COPY --from=builder /app/node_modules ./node_modules
COPY --from=builder /app/package.json ./package.json
COPY --from=builder /app/next.config.ts ./next.config.ts
EXPOSE 3000
CMD ["node", "node_modules/next/dist/bin/next", "start", "-p", "3000"]
```

`.build.yml` 的 `context: src`，所以 Dockerfile 里 `COPY . .` 拷的就是 `src/` 内容。需要开机做迁移/定时任务时，可换成 `start.sh` 作 `CMD`（先 migrate / 起 cron，再 `exec next start`）。

> **多架构构建提示**：确认项目**不含任何原生二进制依赖**（如 `better-sqlite3`、`sharp` 等）时，可在 `builder` 阶段写 `FROM --platform=$BUILDPLATFORM node:20 AS builder`（仅 `runner` 保持目标架构），避免 GitHub Actions 构建 `linux/arm64` 时 QEMU 模拟 Node 卡死；含原生依赖则保持普通 `FROM node:20 AS builder`，避免把 amd64 原生模块拷进 arm64 镜像。

### docker-compose.yml

```yaml
services:
  <appid>:
    image: "dootask/<appid>:${APP_VERSION}"
    restart: unless-stopped
    environment:
      - TZ=${TIMEZONE:-PRC}
      - APP_ID=${APP_ID}                                   # 可选：若 SDK 用默认环境变量读 APP_ID 时映射
      - <APPID>_ADMIN_USER_IDS=${<APPID>_ADMIN_USER_IDS}   # 来自 fields(user_select)
    volumes:
      - <appid>-data:/app/data          # SQLite 等持久化
volumes:
  <appid>-data:
```

不写 `ports`（由主 nginx 反代）；容器内监听 `3000`。商店会自动向容器注入 `DOOTASK_APP_ID` 和独立密钥 `APP_SECRET`。需要主程序数据库的话，用内置变量 `${DB_HOST}`/`${DB_PORT}`/`${DB_DATABASE}`/`${DB_USERNAME}`/`${DB_PASSWORD}`（见 `references/config-yml.md`），但 JS/TS 全栈一般自带 SQLite，挂卷即可。

### nginx.conf（Next basePath 模式，最简单）

```nginx
location /apps/<appid>/ {
    proxy_http_version 1.1;
    proxy_set_header Host              $host;
    proxy_set_header X-Real-IP         $remote_addr;
    proxy_set_header X-Forwarded-For   $proxy_add_x_forwarded_for;
    proxy_set_header X-Forwarded-Proto $scheme;
    proxy_pass http://<appid>:3000;     # 显式端口！且不加末尾 /（Next 已用 basePath 接管前缀，不要剥）
}
```

**两个要点**：① 上游**必须写端口** `:3000`（漏写会默认打到 80 → 502）；② 因为 Next 用 basePath 自己接管了 `/apps/<appid>`，这里 `proxy_pass` **不加末尾 `/`**、不剥前缀——与下文代理/剥前缀模式正相反。

### DooTask 集成（协议 v2）

- **前端**：用一个 Bridge 模块/组件（客户端动态 `import('@dootask/tools')`）在最外层握手一次（`ready()` 或 `isHosted()`），同步主题（`getTheme`/`onThemeChange`）、安全区（`getSafeArea`/`onSafeAreaChange`）与胶囊位置（`getCapsuleRect`/`onCapsuleChange`）；脱离宿主（`DooTaskError` 且 `code === 'unsupported'`）时自动降级。
- **鉴权**：菜单 `url` 只带 `?theme={system_theme}&lang={system_lang}`。前端调用自己后端时每次 `await getAppToken()` 放 `Authorization: Bearer <token>`；后端提取 Bearer 令牌，用 `DooTaskClient` 调 `users/info` 反查真实用户（带 60 秒短缓存，不信任前端自报的 `x-user-id`）。
- **下载**：导出/附件下载走后端签发的短时一次性链接交给 `download(url)`，URL 不带令牌。
- **高频工程避坑**：
  - **TanStack Start + Tailwind v4 构建与分层**：`styles.css` 写 `@import 'tailwindcss' source('./');` 限定扫描范围、自定义基础类放进 `@layer components`（避免优先级覆盖 `w-*`/`pl-*` 工具类）；`src/` 同时配 `.gitignore` 与 `.dockerignore`（排除 `node_modules`/`.output`/`.nitro`/`.tanstack`），防止宿主编译的原生模块（如 `better-sqlite3`）跨 Node 版本污染镜像，或 SSR 二次扫描 `.output/` 造成客户端与 SSR 的 CSS 哈希不一致（404），构建后核对两侧产物 CSS 文件名一致。
  - **SQLite 单例**：Nitro/Rollup 多 chunk 可能重复初始化模块，将 `better-sqlite3`（WAL）实例挂在 `globalThis[Symbol.for('<appid>.db.singleton')]` 复用同一连接。
  - **容器内定时任务（cron）鉴权**：切勿让 cron 带裸 `x-user-id` 请求自己接口，改用容器内随机生成的 `x-cron-secret`；后台主动发通知走机器人令牌或 `service_permissions` + `dts_` 后台服务令牌。
  - **SSR 偏好与草稿**：从 `localStorage` 恢复视图模式（如简洁/详细）时注意避免 SSR 首帧与客户端 hydration 不一致（客户端渲染后再切或 client-only）；长表单建议按 `userid` 自动存 `localStorage` 草稿（提交后清空、展示「已恢复 · 清空」），防止切后台被系统回收丢数据。
  - **Radix Select 空值**：Radix Select 不允许 `<SelectItem value="">`，若表单选项含空值需用内部哨兵值转换，否则打开即崩溃。
- **最小示例**：首页 `ready()` + `getUserInfo()` 显示当前用户名，并带上 `Authorization: Bearer ${await getAppToken()}` 调一次 `/apps/<appid>/api/ping` 验证后端反查用户成功。API 速查见 `references/tools.md`，样式规范见 `references/ui-alignment.md`。

### 变体

- **TanStack Start**（1:1 扁平样板 `ref:crm`）：`vite.config.ts` 设 `base: '/apps/<appid>/'`（用 `tanstackStart()` + `nitro` 插件），Dockerfile 多阶段构建后 `CMD ["node", ".output/server/index.mjs"]`、监听 3000。nginx 需**两个 location**：先 `location /apps/<appid>/assets/ { proxy_pass http://<appid>:3000/assets/; }`（剥前缀映射 vite 静态产物，必须放在前面），再 `location /apps/<appid>/ { proxy_pass http://<appid>:3000; }`（SSR + API，不剥前缀）。其余（compose/字段/菜单/鉴权）一致。
- **后端用 Go/Python（仅按需）**：参照 `ref:approve`（Go，容器监听 80）、`ref:ai`（Python，监听 5001）。容器监听自己的端口，nginx 写 `proxy_pass http://<appid>:<该端口>`（是否加末尾 `/` 看后端是否自己处理前缀）。Go/Python 后端同样直接校验请求头的 `Authorization: Bearer <应用令牌>`（调用 `users/info` 反查并短缓存）。

### 构建

`docker build -t dootask/<appid>:<版本> -f src/Dockerfile src`（`scripts/build_image.sh` 已封装）。

参照样板：`ref:crm`（**TanStack Start 1:1 扁平样板**）、`ref:asset-hub`（**Next.js 全栈样板**，含 `docs/rules/`）、`ref:approve`（Go + MySQL）、`ref:ai`（Python + Vite 前端，单进程 5001 端口同托管 `static/ui` + API）。

---

## 形态 B：代理 + 上游官方镜像型

集成一个现成开源服务：跑它的官方镜像，外面套一个自建轻量代理容器做鉴权与前缀处理。

```
<appid>/
├── config.yml
├── logo.png
├── README*.md
├── AGENTS.md
├── .build.yml                  # 只构建代理镜像 dootask/<appid>
├── src/                        # 代理源码（Node/Express 等）
└── <版本>/
    ├── config.yml
    ├── docker-compose.yml
    ├── nginx.conf
    └── CHANGELOG*.md
```

`docker-compose.yml`（参照 `ref:memos`）：

```yaml
services:
  <upstream>:
    image: dootask/<upstream>:1.2.3      # 上游官方镜像，固定版本，不用 ${APP_VERSION}
    restart: always
    volumes:
      - <appid>-data:/path/in/upstream
    environment:
      - SOME_UPSTREAM_ENV=prod

  <appid>-proxy:
    image: dootask/<appid>:${APP_VERSION}      # 自建代理，跟随插件版本
    restart: always
    depends_on:
      - <upstream>
    environment:
      - PROXY_PORT=7070
      - UPSTREAM=http://<upstream>:5230        # 容器间用服务名互访
      - DOOTASK_URL=http://nginx               # 回连主程序
      - PUBLIC_BASE=/apps/<appid>
      - ADMIN_USER_IDS=${ADMIN_USER_IDS}       # 来自 fields(user_select)
      - INTERNAL_SECRET=${INTERNAL_SECRET}     # 来自 fields(password, default $random:48)

volumes:
  <appid>-data:
```

`nginx.conf`：把 `/apps/<appid>/` 反代到 `http://<appid>-proxy:7070/`（这里**末尾带 `/` 剥前缀**，因为代理与上游看的是根相对路径）；SSE/WebSocket 单独 `location` 关 buffering、带 `Upgrade`/`Connection`、超时调到 `86400s`。

要点：上游镜像版本**固定写死**（升级上游 = 改这里）；入口引导页先用 `@dootask/tools` 握手拿应用令牌（`getAppToken()`）、主题与语言，POST 交给代理用 Bearer 调 `users/info` 校验后换取一次性票据进入上游，**不在 URL 暴露用户令牌**（参照 `ref:memos` 最新实现）。

参照样板：`ref:memos`（包在 `dootask-plugin/` 子目录）。

---

## 形态 C：纯前端静态型

只有前端、无业务后端。DooTask 通过主 nginx 反代到容器，所以最稳的做法是打一个仅托管静态资源的小镜像。

```
<appid>/
├── config.yml
├── logo.svg
├── README*.md
├── AGENTS.md
├── .build.yml
├── src/
│   ├── Dockerfile              # 构建前端 → 产物交给 nginx:alpine 托管
│   └── ...(前端工程)
└── <版本>/
    ├── config.yml             # menu_items + permissions（若需调主程序接口）+ require_version(>=1.11.0)
    ├── docker-compose.yml
    ├── nginx.conf
    └── CHANGELOG*.md
```

`src/Dockerfile` 多阶段：`FROM --platform=$BUILDPLATFORM node:20 AS builder` 构建前端（纯静态无原生依赖，用 `$BUILDPLATFORM` 避免 arm64 QEMU 挂起）→ 产物 `COPY` 进 `nginx:alpine` 的 `/usr/share/nginx/html`。前端 base path 仍要设成 `/apps/<appid>/`（Vite `base`、或框架对应配置）。`docker-compose.yml` 只有一个服务 `image: dootask/<appid>:${APP_VERSION}`；容器内 nginx 监听 80，所以版本目录的 `nginx.conf` 写 `proxy_pass http://<appid>:80/`（或省略端口=80）把 `/apps/<appid>/` 反代过去。

前端仍可用 `@dootask/tools` 与主程序交互（`request()`、`toast`、`dialog`、`selectUsers` 等，见 `references/tools.md`），只是没有自己的后端接口。

参照样板：套形态 A 的前端部分，去掉 `app/api` 与后端进程。

---

## 形态 D：纯配置 / 外部打开型（不写代码或独立站点）

两种子情况：

**D1 复用现成镜像**（参照 `ref:mysql-expose-port`）：不建自己的镜像，compose 直接用公共镜像。

```yaml
# <版本>/docker-compose.yml
services:
  <appid>:
    image: nginx:alpine               # 或任何现成镜像
    restart: unless-stopped
    ports:
      - "${PROXY_PORT}:3306"          # 这类「暴露端口」插件才需要 ports
    volumes:
      - './data/nginx.conf:/etc/nginx/nginx.conf'
```

顶层 `config.yml` 可带 `fields`（端口等）。没有 `src/`、`.build.yml`，无需构建镜像。

**D2 外部打开入口（`external: true`）**：连容器都可不要，只在 `<版本>/config.yml` 里加一个 `menu_items`（`key` 必填、`external: true`、`url` 指向外部地址）。若外部站点也需要接入 `@dootask/tools`（拿应用令牌、主题、弹窗、选人、操作主程序），在 `config.yml` 中配置 `origins: ["https://app.example.com"]` 与 `permissions`，浏览器打开时主程序会走 `launch_code` + `/bridge` 自动完成桥接。

参照样板：`ref:mysql-expose-port`（D1）。
