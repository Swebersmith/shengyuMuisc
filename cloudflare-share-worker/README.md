# 声屿Music 分享页服务（Cloudflare Workers）

默认绑定域名：`https://symusic.531741.xyz`

用于承接鸿蒙端 **声屿Music** 的「本软件分享」，将歌曲封面、歌名、歌手、实时同步歌词与在线试听流渲染为移动端自适应网页，同时内置微信 / QQ 卡片 OpenGraph 预览元数据。

## 功能特性

- **极简短链 + 30 天保留**：已绑定 `SHARE_KV`（并在 `wrangler.jsonc` 中声明，避免 Git 自动部署覆盖绑定），App 调用 `POST /api/share` 即可生成 `https://symusic.531741.xyz/s/<8位短码>`。
- **零参数官方校验路由**：即使在无状态降级模式也仅使用 `/m/:platform/:id` 纯路径（彻底禁用 URL 查询参数反射渲染），服务端直接向官方接口校验歌名、歌手、专辑、封面与双语同步歌词，配合严格 CSP 与封面域名白名单防止被第三方恶意利用。
- **防盗链流式音频代理**：`/api/audio/:id` 与 `/api/stream/:platform/:id` 支持 `GET`/`HEAD`、`Range` 206 分片、音频 MIME 校验与平台 `Referer` 透传，优先使用 App 提交的音质直链并在过期时自动通过 `BACKUP_AUDIO_API` 刷新。
- **全 5 平台官方直达**：支持网易云音乐、QQ 音乐、酷狗音乐、酷我音乐、咪咕音乐一键跳转原平台收听。

## 快速部署

### 方式一：命令行部署（Wrangler）

```bash
cd cloudflare-share-worker
npm install
npx wrangler login

# （推荐）创建 KV 命名空间以启用 /s/xxxx 短链与音频流代理
npx wrangler kv namespace create SHARE_KV
# 将控制台输出的 id 填入 wrangler.jsonc 并取消 kv_namespaces 注释，然后同步类型：
npm run types

# 一键部署并自动绑定自定义域名 symusic.531741.xyz
npm run deploy
```

### 方式二：Cloudflare 控制台直连 GitHub 自动部署

1. 登录 Cloudflare Dashboard → **Workers & Pages** → **Create** → **Connect to Git**，选择本仓库 `Swebersmith/shengyuMuisc`。
2. **Root directory（根目录）** 填写：`cloudflare-share-worker`。
3. Build command 留空，Deploy command 填写：`npx wrangler deploy`。
4. 在 Worker 的 **Settings → Domains & Routes** 确认已绑定 `symusic.531741.xyz`；在 **Settings → Bindings** 添加一个 KV Namespace 绑定，变量名设为 `SHARE_KV`。
5. （可选）若希望音频直链过期后仍自动续播，可在 **Settings → Variables** 添加 `BACKUP_AUDIO_API`（兼容 GD 格式的音频解析接口地址）。

## 接口说明

- `GET /api/health`：健康检查与 KV 绑定状态。
- `POST /api/share`：创建分享记录并返回 `{ ok, id, shareUrl, mode }`。
- `GET /s/:id`：渲染 KV 分享播放页。
- `GET /play?...`：渲染无状态分享播放页。
- `GET /api/audio/:id`：带 `Range` 与 `Referer` 头的流式音频代理。
