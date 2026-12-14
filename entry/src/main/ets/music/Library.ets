import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { apiEndpoint, DEFAULT_ENDPOINT } from './GdMusic';
import { NeteaseAccount } from './NeteaseAuth';
import { BITRATES, NeteasePlaylist, Song } from './Songs';
import { normalizeThemePreference, ThemePreference } from '../ui/AppTheme';
import { WebSheetSummary } from './WebAudioBridge';

export interface LibraryData {
  neteaseAccount?: NeteaseAccount;
  playlists: NeteasePlaylist[];
  lastQueue: Song[];
  webSheetsCache: WebSheetSummary[];
  webQuality: number;
  webAutoRelease: boolean;
  webPrimaryEngine: boolean;
  activeLxSourceId: string;
  lxPrimaryEngine: boolean;
  themeMode: ThemePreference;
  cloudConfigUpdatedAt: number;
  cloudAutoSync: boolean;
  cloudAdminPassword: string;
  searchHistory: string[];
  lastSong?: Song;
  source: string;
  quality: number;
  endpoint: string;
}

interface StoredPrefs {
  neteaseAccount?: NeteaseAccount;
  searchHistory?: string[];
  lastSong?: Song;
  source?: string;
  quality?: number;
  webQuality?: number;
  webAutoRelease?: boolean;
  webPrimaryEngine?: boolean;
  activeLxSourceId?: string;
  lxPrimaryEngine?: boolean;
  themeMode?: string;
  cloudConfigUpdatedAt?: number;
  cloudAutoSync?: boolean;
  cloudAdminPassword?: string;
  endpoint?: string;
}

export class Library {
  private store?: preferences.Preferences;
  private playlistsPath: string = '';
  private queuePath: string = '';
  private webSheetsPath: string = '';
  private writes: Promise<void> = Promise.resolve();

  load(context: common.UIAbilityContext): LibraryData {
    this.store = preferences.getPreferencesSync(context, { name: 'sound_isle' });
    this.playlistsPath = context.filesDir + '/netease_playlists.json';
    this.queuePath = context.filesDir + '/last_queue.json';
    this.webSheetsPath = context.filesDir + '/web_sheets_cache.json';
    const value = this.store.getSync('library', '{}') as string;
    const data = JSON.parse(value) as StoredPrefs;
    let playlists: NeteasePlaylist[] = [];
    try {
      if (this.playlistsPath && fileIo.accessSync(this.playlistsPath)) {
        const raw = fileIo.readTextSync(this.playlistsPath);
        const parsed = JSON.parse(raw) as NeteasePlaylist[];
        if (Array.isArray(parsed)) {
          playlists = parsed.filter((item) => Boolean(item && item.id && item.name && Array.isArray(item.songs)));
        }
      }
    } catch (_) {
      playlists = [];
    }
    let lastQueue: Song[] = [];
    try {
      if (this.queuePath && fileIo.accessSync(this.queuePath)) {
        const rawQueue = fileIo.readTextSync(this.queuePath);
        const parsedQueue = JSON.parse(rawQueue) as Song[];
        if (Array.isArray(parsedQueue)) {
          lastQueue = parsedQueue.filter((item) => Boolean(item && item.id && item.title));
        }
      }
    } catch (_) {
      lastQueue = [];
    }
    let webSheetsCache: WebSheetSummary[] = [];
    try {
      if (this.webSheetsPath && fileIo.accessSync(this.webSheetsPath)) {
        const rawSheets = fileIo.readTextSync(this.webSheetsPath);
        const parsedSheets = JSON.parse(rawSheets) as WebSheetSummary[];
        if (Array.isArray(parsedSheets)) {
          webSheetsCache = parsedSheets.filter((item) => Boolean(item && item.name && item.sheetIndex >= 0));
        }
      }
    } catch (_) {
      webSheetsCache = [];
    }
    const acct = data.neteaseAccount && data.neteaseAccount.uid && data.neteaseAccount.cookie
      ? data.neteaseAccount
      : undefined;
    return {
      neteaseAccount: acct,
      playlists: playlists,
      lastQueue: lastQueue,
      webSheetsCache: webSheetsCache,
      webQuality: typeof data.webQuality === 'number' && BITRATES.includes(data.webQuality) ? data.webQuality : 320,
      webAutoRelease: data.webAutoRelease !== false,
      webPrimaryEngine: false,
      activeLxSourceId: typeof data.activeLxSourceId === 'string' ? data.activeLxSourceId : '',
      lxPrimaryEngine: true,
      themeMode: normalizeThemePreference(data.themeMode),
      cloudConfigUpdatedAt: typeof data.cloudConfigUpdatedAt === 'number' && data.cloudConfigUpdatedAt > 0
        ? data.cloudConfigUpdatedAt
        : 0,
      cloudAutoSync: data.cloudAutoSync !== false,
      cloudAdminPassword: typeof data.cloudAdminPassword === 'string' ? data.cloudAdminPassword : '',
      searchHistory: Array.isArray(data.searchHistory)
        ? data.searchHistory.filter((item) => typeof item === 'string' && item.trim().length > 0).slice(0, 16)
        : [],
      lastSong: data.lastSong && data.lastSong.id ? data.lastSong : undefined,
      source: 'netease',
      quality: typeof data.quality === 'number' && BITRATES.includes(data.quality) ? data.quality : 320,
      endpoint: typeof data.endpoint === 'string' ? apiEndpoint(data.endpoint) || DEFAULT_ENDPOINT : DEFAULT_ENDPOINT
    };
  }

  saveWebSheets(sheets: WebSheetSummary[]): Promise<void> {
    if (!this.webSheetsPath) {
      return Promise.resolve();
    }
    const snapshot = JSON.stringify(sheets.slice(0, 120));
    const write = this.writes.catch(() => {}).then(async () => {
      if (!this.webSheetsPath) {
        return;
      }
      const file = fileIo.openSync(this.webSheetsPath,
        fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.READ_WRITE);
      try {
        fileIo.writeSync(file.fd, snapshot);
      } finally {
        fileIo.closeSync(file);
      }
    });
    this.writes = write;
    return write;
  }

  save(source: string, quality: number, endpoint: string, playlists: NeteasePlaylist[],
    lastSong?: Song, searchHistory?: string[], neteaseAccount?: NeteaseAccount, lastQueue?: Song[],
    webQuality?: number, webAutoRelease?: boolean, webPrimaryEngine?: boolean,
    activeLxSourceId?: string, lxPrimaryEngine?: boolean, themeMode?: ThemePreference,
    cloudConfigUpdatedAt?: number, cloudAutoSync?: boolean, cloudAdminPassword?: string): Promise<void> {
    // Favorites are no longer stored locally — they sync directly with the logged-in NetEase Liked Playlist.
    const prefsData: StoredPrefs = {
      neteaseAccount: neteaseAccount,
      searchHistory: Array.isArray(searchHistory) ? searchHistory.slice(0, 16) : [],
      lastSong: lastSong,
      source: source,
      quality: quality,
      webQuality: webQuality ?? 320,
      webAutoRelease: webAutoRelease !== false,
      webPrimaryEngine: webPrimaryEngine !== false,
      activeLxSourceId: activeLxSourceId ?? '',
      lxPrimaryEngine: lxPrimaryEngine !== false,
      themeMode: themeMode ?? 'system',
      cloudConfigUpdatedAt: cloudConfigUpdatedAt ?? 0,
      cloudAutoSync: cloudAutoSync !== false,
      cloudAdminPassword: cloudAdminPassword ?? '',
      endpoint: endpoint
    };
    const prefsSnapshot = JSON.stringify(prefsData);
    const playlistsSnapshot = JSON.stringify(playlists);
    const queueSnapshot = lastQueue !== undefined ? JSON.stringify(lastQueue.slice(0, 300)) : '';
    const write = this.writes.catch(() => {}).then(async () => {
      if (!this.store) {
        throw new Error('本地乐库暂时无法保存。');
      }
      this.store.putSync('library', prefsSnapshot);
      await this.store.flush();
      if (this.playlistsPath) {
        const file = fileIo.openSync(this.playlistsPath,
          fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.READ_WRITE);
        try {
          fileIo.writeSync(file.fd, playlistsSnapshot);
        } finally {
          fileIo.closeSync(file);
        }
      }
      if (this.queuePath && queueSnapshot) {
        const qFile = fileIo.openSync(this.queuePath,
          fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC | fileIo.OpenMode.READ_WRITE);
        try {
          fileIo.writeSync(qFile.fd, queueSnapshot);
        } finally {
          fileIo.closeSync(qFile);
        }
      }
    });
    this.writes = write;
    return write;
  }
}
