export interface LxQualityInfo {
  type: string;
  size?: string;
  hash?: string;
}

export interface Song {
  id: string;
  title: string;
  artist: string;
  album: string;
  source: string;
  coverId: string;
  lyricId: string;
  coverUrl?: string;
  artistId?: string;
  albumId?: string;
  // LX Music extended platform metadata
  songmid?: string;
  hash?: string;
  strMediaMid?: string;
  albumMid?: string;
  copyrightId?: string;
  lrcUrl?: string;
  interval?: string;
  durationMs?: number;
  qualitys?: LxQualityInfo[];
}

export interface NeteaseArtistDetail {
  id: string;
  name: string;
  avatarUrl: string;
  briefDesc: string;
  musicSize: number;
  albumSize: number;
  hotSongs: Song[];
}

export interface NeteaseAlbumDetail {
  id: string;
  name: string;
  artist: string;
  artistId: string;
  coverUrl: string;
  company: string;
  publishTime: number;
  description: string;
  songs: Song[];
}

export interface NeteasePlaylist {
  id: string;
  name: string;
  coverUrl: string;
  creator: string;
  description: string;
  trackCount: number;
  playCount: number;
  updatedAt: number;
  songs: Song[];
  isLocal?: boolean;
  platform?: string; // 'netease' | 'qq' | 'local'
}

export interface NeteasePlaylistSummary {
  id: string;
  name: string;
  coverUrl: string;
  creator: string;
  trackCount: number;
  playCount: number;
  subscribed: boolean;
  tags?: string[];
  copywriter?: string;
}

export interface NeteaseChartTrackPreview {
  title: string;
  artist: string;
}

export interface NeteaseChartItem {
  id: string;
  name: string;
  coverUrl: string;
  description: string;
  updateFrequency: string;
  playCount: number;
  trackCount: number;
  toplistType: string;
  tracks: NeteaseChartTrackPreview[];
}

export interface NeteaseStyleGroup {
  id: number;
  name: string;
  tags: string[];
}

export interface QqTagItem {
  id: number;
  name: string;
}

export interface QqTagGroup {
  name: string;
  items: QqTagItem[];
}

export interface HotSearchItem {
  word: string;
  query: string;
  badge?: string;
}

export interface SearchArtistItem {
  id: string;
  name: string;
  avatarUrl: string;
  musicSize: number;
  albumSize: number;
  platform: string; // 'wy' | 'tx'
}

export interface SearchAlbumItem {
  id: string;
  name: string;
  artist: string;
  artistId: string;
  coverUrl: string;
  publishTime: number;
  publishDate: string;
  songCount: number;
  platform: string; // 'wy' | 'tx'
}

export interface NeteaseStylePreset {
  name: string;
  hint: string;
  tint: string;
  tile: string;
  icon: Resource;
}

export interface CuratedPlaylistPreset {
  id: string;
  name: string;
  subtitle: string;
  accent: string;
  tint: string;
}

export interface MusicSource {
  id: string;
  label: string;
}

export const SOURCES: MusicSource[] = [
  { id: 'netease', label: '网易云' },
  { id: 'tencent', label: 'QQ音乐' }
];

export const LX_PLATFORMS: MusicSource[] = [
  { id: 'wy', label: '网易云' },
  { id: 'tx', label: 'QQ音乐' },
  { id: 'kg', label: '酷狗' },
  { id: 'kw', label: '酷我' },
  { id: 'mg', label: '咪咕' }
];

export const WEB_SOURCES: MusicSource[] = [
  { id: 'netease', label: '网易云' },
  { id: 'tencent', label: 'QQ' },
  { id: 'kuwo', label: '酷我' },
  { id: 'bilibili', label: 'B站' },
  { id: 'tidal', label: 'Tidal' },
  { id: 'qobuz', label: 'Qobuz' },
  { id: 'apple', label: '苹果' },
  { id: 'ytmusic', label: '油管' },
  { id: 'embeat', label: 'Embeat' }
];

export const CURATED_CHARTS: CuratedPlaylistPreset[] = [
  { id: '3778678', name: '网易云热歌榜', subtitle: '全网正在循环的热门好歌', accent: '#A9EFAD', tint: '#1C3B2E' },
  { id: '19723756', name: '网易云飙升榜', subtitle: '每日热度飙升新曲', accent: '#9EE8E5', tint: '#17363B' },
  { id: '3779629', name: '网易云新歌榜', subtitle: '近期上线精选单曲', accent: '#D8C7FF', tint: '#2D2442' },
  { id: '2884035', name: '网易云原创榜', subtitle: '独立音乐人原创作品', accent: '#FFD2A6', tint: '#3B2C1F' },
  { id: 'qqtop:26', name: 'QQ音乐热歌榜', subtitle: 'QQ 音乐全站热播金曲', accent: '#A9EFAD', tint: '#1B3A2C' },
  { id: 'qqtop:62', name: 'QQ音乐飙升榜', subtitle: 'QQ 音乐当日热度飙升', accent: '#9EE8E5', tint: '#16353A' }
];

export const NETEASE_STYLE_PRESETS: NeteaseStylePreset[] = [
  { name: '华语', hint: '经典与流行', tint: '#A9EFAD', tile: '#1C372A', icon: $r('sys.symbol.waveform') },
  { name: '流行', hint: '全网高热歌单', tint: '#9EE8E5', tile: '#17363A', icon: $r('sys.symbol.flame_fill') },
  { name: '民谣', hint: '吉他与故事', tint: '#FFD6A5', tile: '#3B2C1E', icon: $r('sys.symbol.music_note_list') },
  { name: '古风', hint: '国风韵律', tint: '#F5B8C8', tile: '#3A2129', icon: $r('sys.symbol.star_fill') },
  { name: '电子', hint: '律动节拍', tint: '#D8C7FF', tile: '#2B2242', icon: $r('sys.symbol.headphones') },
  { name: '轻音乐', hint: '专注与放松', tint: '#B8E9C2', tile: '#1D332B', icon: $r('sys.symbol.moon') },
  { name: 'R&B/Soul', hint: '丝滑节奏灵魂', tint: '#9BD2FF', tile: '#1A2D42', icon: $r('sys.symbol.music_fill') },
  { name: '说唱', hint: '中文与欧美 Hip-Hop', tint: '#FFC2A1', tile: '#3C261E', icon: $r('sys.symbol.waveform_circle') },
  { name: '摇滚', hint: '热血现场感', tint: '#FFAAA5', tile: '#3D2222', icon: $r('sys.symbol.flame_fill') },
  { name: '爵士', hint: '深夜微醺氛围', tint: '#E2C9FF', tile: '#2C233D', icon: $r('sys.symbol.moon') },
  { name: 'ACG', hint: '动漫游戏原声', tint: '#9FECE2', tile: '#173836', icon: $r('sys.symbol.music') },
  { name: '治愈', hint: '温柔抚平情绪', tint: '#C2F2C8', tile: '#1E3829', icon: $r('sys.symbol.heart_fill') }
];

export const DEFAULT_STYLE_GROUPS: NeteaseStyleGroup[] = [
  { id: 0, name: '语种', tags: ['华语', '欧美', '日语', '韩语', '粤语'] },
  { id: 1, name: '风格', tags: ['流行', '摇滚', '民谣', '电子', '说唱', '轻音乐', '爵士', 'R&B/Soul', '古风', '古典', '金属', '英伦'] },
  { id: 2, name: '场景', tags: ['清晨', '夜晚', '学习', '工作', '午休', '运动', '旅行', '驾车'] },
  { id: 3, name: '情感', tags: ['怀旧', '清新', '浪漫', '伤感', '治愈', '放松', '孤独', '快乐'] },
  { id: 4, name: '主题', tags: ['影视原声', 'ACG', '经典', '翻唱', '吉他', '钢琴', '器乐', '榜单'] }
];

export const DEFAULT_QQ_TAG_GROUPS: QqTagGroup[] = [
  { name: '语种', items: [{ id: 165, name: '国语' }, { id: 167, name: '英语' }, { id: 168, name: '韩语' }, { id: 166, name: '粤语' }, { id: 169, name: '日语' }] },
  { name: '流派', items: [{ id: 6, name: '流行' }, { id: 15, name: '轻音乐' }, { id: 11, name: '摇滚' }, { id: 28, name: '民谣' }, { id: 8, name: 'R&B' }, { id: 24, name: '电子' }, { id: 21, name: '爵士' }, { id: 12, name: '嘻哈' }] },
  { name: '主题', items: [{ id: 39, name: 'ACG' }, { id: 136, name: '经典' }, { id: 146, name: '网络歌曲' }, { id: 133, name: '影视' }, { id: 141, name: 'KTV热歌' }] },
  { name: '心情', items: [{ id: 52, name: '伤感' }, { id: 122, name: '安静' }, { id: 117, name: '快乐' }, { id: 116, name: '治愈' }, { id: 125, name: '励志' }, { id: 59, name: '甜蜜' }] },
  { name: '场景', items: [{ id: 78, name: '睡前' }, { id: 102, name: '夜店' }, { id: 101, name: '学习' }, { id: 99, name: '运动' }, { id: 85, name: '开车' }, { id: 76, name: '约会' }] }
];

export const BITRATES: number[] = [128, 192, 320, 740, 999];

export function songKey(song: Song): string {
  return song.source + ':' + song.id;
}

export function sourceLabel(id: string): string {
  if (id === 'gdweb') {
    return '网页版';
  }
  if (id === 'qs') {
    return '汽水音乐';
  }
  const foundLx = LX_PLATFORMS.find((source) => source.id === id);
  if (foundLx) {
    return foundLx.label;
  }
  const foundApi = SOURCES.find((source) => source.id === id);
  if (foundApi) {
    return foundApi.label;
  }
  const foundWeb = WEB_SOURCES.find((source) => source.id === id);
  if (foundWeb) {
    return foundWeb.label;
  }
  return id;
}

export function toLxPlatformId(source: string): string {
  switch (source) {
    case 'wy':
    case 'netease':
      return 'wy';
    case 'tx':
    case 'tencent':
      return 'tx';
    case 'kg':
    case 'kugou':
      return 'kg';
    case 'kw':
    case 'kuwo':
      return 'kw';
    case 'mg':
    case 'migu':
      return 'mg';
    default:
      return '';
  }
}

export function isLxOnlyPlatform(source: string): boolean {
  return source === 'tx' || source === 'kg' || source === 'kw' || source === 'mg';
}

export function bitrateToLxQuality(bitrate: number): string {
  if (bitrate >= 999) {
    return 'flac24bit';
  }
  if (bitrate >= 740) {
    return 'flac';
  }
  if (bitrate >= 320) {
    return '320k';
  }
  return '128k';
}

export function lxQualityToBitrate(quality: string): number {
  const lower = quality.toLowerCase();
  if (lower.includes('24bit') || lower.includes('hires') || lower.includes('master') || lower.includes('atmos')) {
    return 999;
  }
  if (lower.includes('flac') || lower.includes('ape') || lower.includes('wav')) {
    return 740;
  }
  if (lower.includes('320')) {
    return 320;
  }
  return 128;
}

export function lxQualityDisplayLabel(quality: string): string {
  const lower = quality.toLowerCase();
  if (lower === 'master' || lower === 'jymaster') {
    return '母带';
  }
  if (lower === 'atmos' || lower === 'atmos_plus' || lower === 'spatial') {
    return '全景声';
  }
  if (lower === 'flac24bit' || lower === 'hires') {
    return '24bit';
  }
  if (lower === 'flac') {
    return 'FLAC';
  }
  if (lower === '320k') {
    return '320k';
  }
  if (lower === '192k') {
    return '192k';
  }
  if (lower === '128k') {
    return '128k';
  }
  return quality.toUpperCase();
}

export function qualityLabel(bitrate: number): string {
  if (bitrate === 740) {
    return '16bit';
  }
  if (bitrate === 999) {
    return '24bit';
  }
  return bitrate + ' kbps';
}

export function durationLabel(milliseconds: number): string {
  const seconds: number = Math.floor(Math.max(milliseconds, 0) / 1000);
  return Math.floor(seconds / 60) + ':' + (seconds % 60).toString().padStart(2, '0');
}

export function formatPlayCount(count: number): string {
  if (!count || count <= 0) {
    return '';
  }
  if (count >= 100000000) {
    return (count / 100000000).toFixed(1) + '亿';
  }
  if (count >= 10000) {
    return Math.round(count / 10000) + '万';
  }
  return count.toString();
}

export function formatSlashDate(ms: number, rawDate: string = ''): string {
  const cleanRaw = rawDate.trim();
  if (cleanRaw) {
    const m = /^(\d{4})[-/](\d{1,2})[-/](\d{1,2})/.exec(cleanRaw);
    if (m) {
      return m[1] + '/' + m[2].padStart(2, '0') + '/' + m[3].padStart(2, '0');
    }
  }
  if (!ms || ms <= 0) {
    return '';
  }
  const d = new Date(ms);
  const y = d.getFullYear();
  const mo = (d.getMonth() + 1).toString().padStart(2, '0');
  const da = d.getDate().toString().padStart(2, '0');
  return y + '/' + mo + '/' + da;
}

export function resizeNeteaseCover(url: string | undefined, size: number = 300): string {
  if (!url) {
    return '';
  }
  const clean = url.trim().replace(/^http:\/\//i, 'https://');
  if (!clean.startsWith('https://')) {
    return '';
  }
  if (clean.includes('music.126.net') && !clean.includes('param=')) {
    return clean + (clean.includes('?') ? '&' : '?') + 'param=' + size + 'y' + size;
  }
  return clean;
}
