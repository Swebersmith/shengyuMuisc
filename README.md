# 声屿Music（SoundIsle）

基于 ArkTS、ArkUI、AVPlayer 与 HarmonyOS NEXT 沉浸式光感视觉规范打造的原生在线音乐播放器，支持 HarmonyOS 5.0（API 12）及以上设备。

仓库内同时包含部署于 **Cloudflare Workers** 的歌曲分享网页服务源码（`cloudflare-share-worker/`），用于生成带封面、实时同步歌词与在线试听流的专属分享页。

---

## 核心特性（v1.4.0）

- **元数据与音频彻底解耦**：
  - 搜索、热搜榜、官方榜单、分类歌单、艺人主页、专辑详情、封面与同步歌词**全部直连网易云音乐与 QQ 音乐等官方接口**，不消耗第三方后端配额。
  - 仅在播放或下载音频流时，按 **`① LX Music 自定义音源（主）→ ② 单通道兼容备用 API → ③ 网页端确认兜底`** 三级顺序解析。
- **全面兼容 LX Music 自定义音源（v1 / v2）**：
  - 内置独立 V8 沙箱与原生 HTTP 桥接（零 CORS），支持本地导入 `.js`、URL 链接导入或直接粘贴脚本，覆盖网易云、QQ 音乐、酷狗、酷我、咪咕五平台及跨平台自动换源。
- **HarmonyOS 原生沉浸动效与视觉**：
  - 接入官方 `HdsTabs` 悬浮光感底栏与状态栏滚动渐进模糊；列表上滑时底栏与迷你播控条联动弹簧变形。
  - 支持迷你播控条 ↔ 全屏播放页跟手一镜到底展开、封面 ↔ 歌词页非线性无缝切换、歌单卡片一镜到底转场，以及原生 `AVSession` 实况窗 / 播控中心 / 音频投播协同。
- **双平台榜单与分类歌单广场**：
  - 顶部支持 **`网易云`** / **`QQ音乐`** 切换，各自下设 **`榜单`** 与 **`歌单`** 二级分类；歌单二级页内置对应平台完整官方多维分类筛选与排序。
- **五维官方搜索与实时双热搜榜**：
  - 搜索首页提供搜索历史、**网易云 & QQ 音乐双实时热搜榜卡片**与热搜歌单；搜索结果覆盖 **`综合` / `歌曲` / `歌单` / `歌手` / `专辑`**，综合页优先展示最佳匹配歌手及其最新三张专辑。
- **统一乐库 & 艺人/专辑双原生主页**：
  - 乐库统一收纳网易云、QQ 音乐与本地歌单，支持网易云账号登录实时同步云端红心喜欢歌单与账号歌单导入；艺人/专辑页顶部提供 **`网易云`** | **`QQ音乐`** 双原生 UI 视图。
- **全 5 平台官方分享 + 声屿Music 网页分享**：
  - 底部弹出分享面板支持网易云、QQ 音乐、酷狗、酷我、咪咕官方单曲分享，以及调用 Cloudflare Workers 生成专属在线播放分享页（封面 + 实时滚动歌词 + 流式音频代理）。

---

## 目录结构

```text
.
├── AppScope/                     # 应用全局配置与图标（bundleName / version）
├── entry/                        # HarmonyOS NEXT 客户端主模块
│   └── src/main/
│       ├── ets/
│       │   ├── music/            # 官方接口（网易云/QQ音乐）、LX 音源引擎、AVPlayer、系统播控与分享
│       │   ├── pages/            # 主页面（首页 / 搜索 / 乐库 / 设置 / 播放页）
│       │   └── ui/               # 发现页、艺人专辑页、分享面板、LX 音源管理、播控弹窗等组件
│       └── resources/rawfile/    # LX Music 沙箱运行环境
├── cloudflare-share-worker/      # Cloudflare Workers 歌曲分享页服务（symusic.531741.xyz）
├── build.ps1                     # Windows 一键编译未签名调试 HAP 脚本
└── LICENSE                       # MIT License
```

---

## 客户端构建与运行

在安装了 **DevEco Studio**（含 HarmonyOS NEXT SDK）的 Windows 环境下运行：

```powershell
.\build.ps1
```

脚本会自动在临时纯英文路径中执行 Hvigor 构建，并在本地 `dist/` 目录生成未签名 HAP（`dist/` 已纳入 `.gitignore`，不会提交到仓库）。若 DevEco Studio 安装在非默认路径，可通过 `-DevEcoHome` 指定：

```powershell
.\build.ps1 -DevEcoHome "D:\Program Files\Huawei\DevEco Studio"
```

真机运行或发布时，请在 DevEco Studio 中配置你自己的签名证书与 Profile。

---

## Cloudflare Workers 分享页部署

分享网页服务源码位于 [`cloudflare-share-worker/`](./cloudflare-share-worker/)，详细配置与一键部署说明请参阅 [`cloudflare-share-worker/README.md`](./cloudflare-share-worker/README.md)。

```bash
cd cloudflare-share-worker
npm install
npx wrangler login
npx wrangler kv namespace create SHARE_KV   # 可选，绑定后启用 /s/<短码> 与防盗链音频流代理
npm run deploy
```

---

## 免责声明

本项目仅供个人技术学习与交流使用，不提供任何受版权保护的音频资源存储或分发服务。所有音乐元数据与第三方自定义音源均来自公开网络或用户自行导入，请遵守相关平台服务协议与当地法律法规。

## 开源协议

本项目基于 [MIT License](./LICENSE) 开源。
