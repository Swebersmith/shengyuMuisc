# 声屿Music 分享与网页版 LX 播放器服务（Cloudflare Workers）

默认绑定域名：`https://symusic.531741.xyz`

用于承接鸿蒙端 **声屿Music** 的「本软件分享」及网页版 **LX Music 自定义音源播放器**，既支持移动端/桌面端在线试听分享歌曲，也支持在网页端导入自定义 LX `.js` 音源脚本进行多平台官方搜索、在线播放与一键修复已失效的分享链接。

## 功能特性

- **云端 KV 双向配置同步（站长配置 + 全员默认只读）**：
  - 支持将 **LX Music 音源脚本列表**、**默认启用音源** 与 **备用音频 API 地址** 持久化存储在 `SHARE_KV`（键名 `config:music_sources_v1`）。
  - 站长通过 Cloudflare Worker Secret `SYNC_ADMIN_PASSWORD` 鉴权（常量时间 SHA-256 校验，绝不落盘到 Git 仓库），可在 **网页版 `/player`** 或 **鸿蒙端「设置 → 云端 KV 音源与 API 同步」** 一键推送更新。
  - 所有打开 `/player`、`/s/:id` 分享页（失效修复）或鸿蒙端 App 的设备均可公开只读自动拉取最新默认音源与备用 API 配置。
- **网页版 LX 音源播放器（`/player`）**：
  - 支持通过 **在线 `.js` 链接**（自动将 GitHub `blob` 链接转换为 `raw` 直链）、**本地 `.js` 文件上传** 或 **粘贴源码** 导入 LX Music 自定义音源脚本；脚本仅保存在浏览器本地 `localStorage` 中，并在同源隔离沙箱 `/lx-sandbox` 内运行。
  - 内置 **网易云音乐、QQ音乐、酷狗、酷我、咪咕** 官方实时搜索、热搜榜与双语同步歌词。
  - 支持音质切换（`128k` / `320k` / `FLAC` / `24bit`）、播放队列、循环/随机模式、Media Session 锁屏播控、浅色/深色主题切换以及一键生成 `/s/:id` 声屿分享页。
- **分享页失效音频恢复（`POST /api/share/:id/audio`）**：
  - 当 `/s/:id` 或 `/m/:platform/:id` 分享页的音频链接过期时，可直接在页面内点击 **「补充 / 更换音源」**：
    1. 使用浏览器中已导入（或现场导入）的 **LX 音源** 为该曲重新解析音频并立即播放，同时支持一键同步更新到 `/s/:id` 分享记录；
    2. 或 **手动粘贴新的音频直链**，服务端自动执行 SSRF 安全拦截与真实音频 MIME 校验后更新，仅修改 `audioUrl` 与音质标签，绝不篡改官方歌名、歌手、专辑与封面。
- **极简短链 + 微信安全加固**：
  - 已绑定 `SHARE_KV`（并在 `wrangler.jsonc` 中声明，避免 Git 自动部署覆盖绑定），`POST /api/share` 生成 `https://symusic.531741.xyz/s/<8位短码>`（保留 30 天）。
  - 彻底禁用 URL 查询参数反射渲染（`/m/:platform/:id` 纯路径校验官方元数据），分享页维持严格 `Content-Security-Policy`（无 `'unsafe-eval'`）、`X-Frame-Options: DENY` 与官方封面域名白名单。
  - 防盗链流式音频代理（`/api/audio/:id`、`/api/stream/:platform/:id`、`/api/lx/play`）全面支持 `GET`/`HEAD`、`Range` 206 分片、音频 MIME 校验与平台 `Referer` 透传。

## 快速部署

### 方式一：命令行部署（Wrangler）

```bash
cd cloudflare-share-worker
npm install
npx wrangler login

# （推荐）创建 KV 命名空间以启用 /s/xxxx 短链与音频流代理
npx wrangler kv namespace create SHARE_KV
# 将控制台输出的 id 填入 wrangler.jsonc，然后同步类型：
npm run types

# 一键部署并自动绑定自定义域名 symusic.531741.xyz
npm run deploy
```

### 方式二：Cloudflare 控制台直连 GitHub 自动部署

1. 登录 Cloudflare Dashboard → **Workers & Pages** → **Create** → **Connect to Git**，选择本仓库 `Swebersmith/shengyuMuisc`。
2. **Root directory（根目录）** 填写：`cloudflare-share-worker`。
3. Build command 留空，Deploy command 填写：`npx wrangler deploy`。
4. 在 Worker 的 **Settings → Domains & Routes** 确认已绑定 `symusic.531741.xyz`；`SHARE_KV` 与默认环境变量已在 `wrangler.jsonc` 中声明。

## 路由与接口说明

### 页面路由
- `GET /`：服务首页（含网页版 LX 播放器与开源仓库入口）。
- `GET /player`（别名 `/web`）：声屿Music 网页版 LX 音源播放器。
- `GET /lx-sandbox`：同源隔离 LX 脚本执行沙箱（仅限本站 `iframe` 加载）。
- `GET /s/:id`：KV 分享播放页（支持失效音频 LX 解析与手动直链补充）。
- `GET /m/:platform/:id`：零查询参数官方校验无状态分享页。

### API 接口
- `GET /api/config/sources`：公开只读获取 KV 中同步的默认 LX 音源列表与备用 API 地址。
- `PUT /api/config/sources` / `POST /api/config/verify`：站长管理密码鉴权（`X-Admin-Password` 对比 Secret `SYNC_ADMIN_PASSWORD`）后写入或校验云端 KV 音源与 API 配置。
- `GET /api/health`：健康检查与 KV / 能力状态。
- `POST /api/share`：创建官方校验的分享记录并返回 `{ ok, id, shareUrl, mode }`。
- `POST /api/share/:id/audio`：校验真实音频流并仅更新已有 `/s/:id` 记录的 `audioUrl`（与白名单音质标签）。
- `GET/HEAD /api/audio/:id` & `/api/stream/:platform/:id`：支持 `Range` 206 与平台 `Referer` 的流式音频代理。
- `GET /api/music/search?p=wy|tx|kg|kw|mg&q=...`：官方多平台歌曲搜索。
- `GET /api/music/hot?p=wy|tx`：官方热搜榜。
- `GET /api/music/lyrics?p=...&id=...`：官方双语同步歌词。
- `POST /api/lx/script` / `POST /api/lx/http` / `POST /api/lx/play-token` / `GET /api/lx/play`：同源防 SSRF 的浏览器 LX 音源拉取、网络桥接与无状态签名流式播放代理。
