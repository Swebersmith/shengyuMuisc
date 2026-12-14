import { common, wantAgent, WantAgent } from '@kit.AbilityKit';
import { audio } from '@kit.AudioKit';
import { avSession } from '@kit.AVSessionKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { image } from '@kit.ImageKit';
import { http } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PlayPhase } from './Player';
import { Song, songKey } from './Songs';

export interface PlaybackSnapshot {
  song: Song;
  phase: PlayPhase;
  elapsed: number;
  duration: number;
  bufferedTime?: number;
  cover: string;
  lyric: string;
  previousId: string;
  nextId: string;
  loopMode: avSession.LoopMode;
  isFavorite: boolean;
}

export interface PlaybackCommands {
  play: () => void;
  pause: () => void;
  stop: () => void;
  previous: () => void;
  next: () => void;
  seek: (position: number) => void;
  setLoopMode: (mode: avSession.LoopMode) => void;
  setTargetLoopMode: (mode: avSession.LoopMode) => void;
  toggleFavorite: (assetId: string) => void;
}

const TAG = 'SoundIsleMedia';
const BACKGROUND_STOP_GRACE_MS = 10000;
const COVER_DECODE_SIZE = 200;
const COVER_FETCH_UA =
  'Mozilla/5.0 (Linux; Android 14; HarmonyOS) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

function sessionState(phase: PlayPhase): avSession.PlaybackState {
  switch (phase) {
    case PlayPhase.Loading:
      return avSession.PlaybackState.PLAYBACK_STATE_BUFFERING;
    case PlayPhase.Playing:
      return avSession.PlaybackState.PLAYBACK_STATE_PLAY;
    case PlayPhase.Paused:
      return avSession.PlaybackState.PLAYBACK_STATE_PAUSE;
    case PlayPhase.Ended:
      return avSession.PlaybackState.PLAYBACK_STATE_COMPLETED;
    case PlayPhase.Error:
      return avSession.PlaybackState.PLAYBACK_STATE_ERROR;
    default:
      return avSession.PlaybackState.PLAYBACK_STATE_STOP;
  }
}

function isActivePhase(phase: PlayPhase): boolean {
  return phase === PlayPhase.Playing || phase === PlayPhase.Loading;
}

export class SystemPlayback {
  private context: common.UIAbilityContext;
  private commands: PlaybackCommands;
  private session?: avSession.AVSession;
  private launch?: WantAgent;
  private audioSessionMgr?: audio.AudioSessionManager;
  private audioSessionActive: boolean = false;
  private backgroundActive: boolean = false;
  private backgroundSuspended: boolean = false;
  private stopBgTimer: number = -1;
  private operations: Promise<void> = Promise.resolve();
  private closed: boolean = false;
  private lastSnapshot?: PlaybackSnapshot;
  private lastMetadataKey: string = '';
  private cachedCoverUrl: string = '';
  private cachedCoverMap?: image.PixelMap;
  private coverFetchToken: number = 0;
  private taskListenersBound: boolean = false;
  private audioSessionListenerBound: boolean = false;

  private readonly onTaskCancel = (info: backgroundTaskManager.ContinuousTaskCancelInfo): void => {
    this.backgroundActive = false;
    this.backgroundSuspended = false;
    this.cancelStopBackgroundTimer();
    if (deviceInfo.apiAvailable(15)) {
      hilog.warn(0x0210, TAG, 'continuousTaskCancel reason=%{public}d', info.reason);
      if (info.reason === backgroundTaskManager.ContinuousTaskCancelReason.USER_CANCEL) {
        this.commands.pause();
      }
    }
  };

  private readonly onTaskSuspend = (info: backgroundTaskManager.ContinuousTaskSuspendInfo): void => {
    if (deviceInfo.apiAvailable(20)) {
      this.backgroundSuspended = info.suspendState;
      hilog.warn(0x0210, TAG, 'continuousTaskSuspend id=%{public}d state=%{public}s',
        info.continuousTaskId, String(info.suspendState));
    } else {
      this.backgroundSuspended = true;
    }
  };

  private readonly onTaskActive = (_info: backgroundTaskManager.ContinuousTaskActiveInfo): void => {
    this.backgroundActive = true;
    this.backgroundSuspended = false;
  };

  private readonly onAudioSessionDeactivated = (_event: audio.AudioSessionDeactivatedEvent): void => {
    this.audioSessionActive = false;
    const latest = this.lastSnapshot;
    if (latest && isActivePhase(latest.phase)) {
      this.commands.pause();
    }
  };

  constructor(context: common.UIAbilityContext, commands: PlaybackCommands) {
    this.context = context;
    this.commands = commands;
    this.bindSystemListeners();
  }

  prepare(snapshot: PlaybackSnapshot): Promise<void> {
    this.lastSnapshot = snapshot;
    return this.enqueue(async () => {
      if (this.closed) {
        return;
      }
      const session = await this.ensureSession();
      if (isActivePhase(snapshot.phase)) {
        await this.ensureAudioSession();
      }
      try {
        await this.writeMetadata(session, snapshot);
        await this.writeState(session, snapshot);
      } finally {
        if (isActivePhase(snapshot.phase)) {
          await session.activate().catch(() => {});
          this.cancelStopBackgroundTimer();
          await this.ensureBackground(false);
        }
        this.triggerCoverDecodeIfNeeded(snapshot);
      }
    });
  }

  // Zero-IPC live position sync so background/foreground refreshes never rewrite stale elapsed=0.
  syncElapsed(elapsedMs: number, durationMs?: number): void {
    if (!this.lastSnapshot) {
      return;
    }
    if (Number.isFinite(elapsedMs) && elapsedMs >= 0) {
      this.lastSnapshot.elapsed = Math.round(elapsedMs);
    }
    if (durationMs !== undefined && Number.isFinite(durationMs) && durationMs > 0) {
      this.lastSnapshot.duration = Math.round(durationMs);
    }
  }

  update(snapshot: PlaybackSnapshot, metadataChanged: boolean = false): void {
    this.lastSnapshot = snapshot;
    this.enqueue(async () => {
      if (this.closed) {
        return;
      }
      let session = this.session;
      if (!session) {
        if (!isActivePhase(snapshot.phase)) {
          return;
        }
        session = await this.ensureSession();
        metadataChanged = true;
      }
      if (isActivePhase(snapshot.phase)) {
        await this.ensureAudioSession();
      }
      try {
        if (metadataChanged) {
          await this.writeMetadata(session, snapshot);
        }
        await this.writeState(session, snapshot);
        if (metadataChanged && isActivePhase(snapshot.phase)) {
          await session.activate().catch(() => {});
        }
      } finally {
        if (isActivePhase(snapshot.phase)) {
          this.cancelStopBackgroundTimer();
          await this.ensureBackground(false);
        } else if (
          snapshot.phase === PlayPhase.Paused ||
          snapshot.phase === PlayPhase.Ended ||
          snapshot.phase === PlayPhase.Error
        ) {
          // Short grace period keeps background protection alive across track switches, retries, and quick resumes,
          // while still releasing promptly on sustained pause to satisfy HarmonyOS consistency checks.
          this.scheduleStopBackground();
        } else {
          this.cancelStopBackgroundTimer();
          await this.stopBackground();
          await this.deactivateAudioSession();
        }
      }
      if (metadataChanged) {
        this.triggerCoverDecodeIfNeeded(snapshot);
      }
    });
  }

  onForeground(freshSnapshot?: PlaybackSnapshot): void {
    if (freshSnapshot) {
      this.lastSnapshot = freshSnapshot;
    }
    const latest = this.lastSnapshot;
    if (!latest || !isActivePhase(latest.phase) || this.closed) {
      return;
    }
    this.enqueue(async () => {
      if (this.closed || !this.lastSnapshot || !isActivePhase(this.lastSnapshot.phase)) {
        return;
      }
      await this.ensureSession();
      await this.ensureAudioSession();
      if (!this.backgroundActive || this.backgroundSuspended) {
        await this.ensureBackground(true);
      }
    });
  }

  onBackground(freshSnapshot?: PlaybackSnapshot): void {
    if (freshSnapshot) {
      this.lastSnapshot = freshSnapshot;
    }
    const latest = this.lastSnapshot;
    if (!latest || this.closed) {
      return;
    }
    if (!isActivePhase(latest.phase)) {
      if (!this.session) {
        return;
      }
      this.enqueue(async () => {
        const current = this.lastSnapshot;
        if (this.closed || !current || isActivePhase(current.phase) || !this.session) {
          return;
        }
        await this.writeState(this.session, current);
      });
      return;
    }
    this.enqueue(async () => {
      const current = this.lastSnapshot;
      if (this.closed || !current || !isActivePhase(current.phase)) {
        return;
      }
      const session = await this.ensureSession();
      await this.ensureAudioSession();
      const metaKey = this.metadataKeyOf(current);
      if (this.lastMetadataKey !== metaKey) {
        await this.writeMetadata(session, current);
      }
      await this.writeState(session, current);
      await session.activate().catch(() => {});
      await this.ensureBackground(!this.backgroundActive || this.backgroundSuspended);
    });
  }

  close(): void {
    this.closed = true;
    this.coverFetchToken++;
    this.cancelStopBackgroundTimer();
    this.unbindSystemListeners();
    this.enqueue(async () => {
      const session = this.session;
      this.session = undefined;
      try {
        await this.stopBackground();
        await this.deactivateAudioSession();
      } finally {
        if (session) {
          await session.destroy().catch(() => {});
        }
        this.releaseCachedCover();
      }
    });
  }

  private bindSystemListeners(): void {
    if (!this.taskListenersBound) {
      this.taskListenersBound = true;
      try {
        if (deviceInfo.apiAvailable(15)) {
          backgroundTaskManager.on('continuousTaskCancel', this.onTaskCancel);
        }
      } catch (error) {
        hilog.warn(0x0210, TAG, 'bind continuousTaskCancel skipped: %{public}s', (error as Error).message || 'unknown');
      }
      try {
        if (deviceInfo.apiAvailable(20)) {
          backgroundTaskManager.on('continuousTaskSuspend', this.onTaskSuspend);
          backgroundTaskManager.on('continuousTaskActive', this.onTaskActive);
        }
      } catch (error) {
        hilog.warn(0x0210, TAG, 'bind continuousTaskSuspend skipped: %{public}s', (error as Error).message || 'unknown');
      }
    }
    if (!this.audioSessionListenerBound) {
      try {
        const mgr = audio.getAudioManager().getSessionManager();
        mgr.on('audioSessionDeactivated', this.onAudioSessionDeactivated);
        this.audioSessionMgr = mgr;
        this.audioSessionListenerBound = true;
      } catch (error) {
        hilog.warn(0x0210, TAG, 'bind AudioSessionManager skipped: %{public}s', (error as Error).message || 'unknown');
      }
    }
  }

  private unbindSystemListeners(): void {
    if (this.taskListenersBound) {
      this.taskListenersBound = false;
      try {
        if (deviceInfo.apiAvailable(15)) {
          backgroundTaskManager.off('continuousTaskCancel', this.onTaskCancel);
        }
      } catch (_) {
        // Ignore listener cleanup errors.
      }
      try {
        if (deviceInfo.apiAvailable(20)) {
          backgroundTaskManager.off('continuousTaskSuspend', this.onTaskSuspend);
          backgroundTaskManager.off('continuousTaskActive', this.onTaskActive);
        }
      } catch (_) {
        // Ignore listener cleanup errors.
      }
    }
    if (this.audioSessionListenerBound && this.audioSessionMgr) {
      this.audioSessionListenerBound = false;
      try {
        this.audioSessionMgr.off('audioSessionDeactivated', this.onAudioSessionDeactivated);
      } catch (_) {
        // Ignore listener cleanup errors.
      }
    }
  }

  private enqueue(work: () => Promise<void>): Promise<void> {
    this.operations = this.operations.then(work).catch((error: Object) => {
      const bizErr = error as BusinessError;
      hilog.warn(0x0210, TAG, 'AVSession op failed code=%{public}d msg=%{public}s',
        bizErr.code ?? -1, bizErr.message || 'unknown');
    });
    return this.operations;
  }

  private async ensureSession(): Promise<avSession.AVSession> {
    if (this.session) {
      return this.session;
    }
    const launch = await wantAgent.getWantAgent({
      wants: [{ bundleName: this.context.abilityInfo.bundleName, abilityName: this.context.abilityInfo.name }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 1,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
    const session = await avSession.createAVSession(this.context, 'SoundIsle', 'audio');
    try {
      session.on('play', this.commands.play);
      session.on('pause', this.commands.pause);
      session.on('stop', this.commands.stop);
      session.on('playPrevious', this.commands.previous);
      session.on('playNext', this.commands.next);
      session.on('seek', this.commands.seek);
      session.on('setLoopMode', this.commands.setLoopMode);
      session.on('toggleFavorite', this.commands.toggleFavorite);
      if (deviceInfo.apiAvailable(18)) {
        session.on('setTargetLoopMode', this.commands.setTargetLoopMode);
      }
      await session.setLaunchAbility(launch);
      if (deviceInfo.apiAvailable(24)) {
        await session.setBackgroundPlayMode(avSession.BackgroundPlayMode.ENABLE_BACKGROUND_PLAY).catch(() => {});
      }
      if (deviceInfo.apiAvailable('26.0.0')) {
        await session.setSupportedLoopModes([
          avSession.LoopMode.LOOP_MODE_LIST,
          avSession.LoopMode.LOOP_MODE_SHUFFLE,
          avSession.LoopMode.LOOP_MODE_SINGLE
        ]).catch(() => {});
      }
      await session.activate();
      this.session = session;
      this.launch = launch;
      return session;
    } catch (error) {
      await session.destroy().catch(() => {});
      throw new Error((error as Error).message || 'Could not initialize AVSession');
    }
  }

  private async ensureAudioSession(): Promise<void> {
    if (this.audioSessionActive || !this.audioSessionMgr) {
      return;
    }
    try {
      const strategy: audio.AudioSessionStrategy = {
        concurrencyMode: audio.AudioConcurrencyMode.CONCURRENCY_DEFAULT
      };
      await this.audioSessionMgr.activateAudioSession(strategy);
      this.audioSessionActive = true;
    } catch (error) {
      hilog.warn(0x0210, TAG, 'activateAudioSession skipped: %{public}s', (error as Error).message || 'unknown');
    }
  }

  private async deactivateAudioSession(): Promise<void> {
    if (!this.audioSessionActive || !this.audioSessionMgr) {
      return;
    }
    this.audioSessionActive = false;
    try {
      await this.audioSessionMgr.deactivateAudioSession();
    } catch (error) {
      hilog.warn(0x0210, TAG, 'deactivateAudioSession skipped: %{public}s', (error as Error).message || 'unknown');
    }
  }

  private metadataKeyOf(snapshot: PlaybackSnapshot): string {
    return [
      songKey(snapshot.song),
      snapshot.song.title,
      snapshot.song.artist,
      snapshot.cover,
      Math.round(snapshot.duration || 0),
      snapshot.lyric ? snapshot.lyric.length : 0,
      snapshot.previousId,
      snapshot.nextId
    ].join('|');
  }

  private writeMetadata(session: avSession.AVSession, snapshot: PlaybackSnapshot): Promise<void> {
    const safeDuration = Number.isFinite(snapshot.duration) && snapshot.duration > 0
      ? Math.round(snapshot.duration)
      : 0;
    const metadata: avSession.AVMetadata = {
      assetId: songKey(snapshot.song),
      title: snapshot.song.title,
      artist: snapshot.song.artist,
      author: snapshot.song.artist,
      album: snapshot.song.album,
      duration: safeDuration,
      previousAssetId: snapshot.previousId,
      nextAssetId: snapshot.nextId,
      lyric: snapshot.lyric
    };
    if (snapshot.cover && /^https?:\/\//i.test(snapshot.cover)) {
      if (this.cachedCoverUrl === snapshot.cover && this.cachedCoverMap) {
        metadata.mediaImage = this.cachedCoverMap;
      } else {
        metadata.mediaImage = snapshot.cover;
      }
    }
    this.lastMetadataKey = this.metadataKeyOf(snapshot);
    return session.setAVMetadata(metadata);
  }

  private writeState(session: avSession.AVSession, snapshot: PlaybackSnapshot): Promise<void> {
    const safeDuration = Number.isFinite(snapshot.duration) && snapshot.duration > 0
      ? Math.round(snapshot.duration)
      : 0;
    const rawElapsed = Number.isFinite(snapshot.elapsed) && snapshot.elapsed > 0
      ? Math.round(snapshot.elapsed)
      : 0;
    const safeElapsed = safeDuration > 0 ? Math.min(rawElapsed, safeDuration) : rawElapsed;
    // CRITICAL: HarmonyOS AVPlaybackState::IsValid() strictly requires speed > 0 (passing 0 causes
    // AVSessionProxy::SetAVPlaybackState to reject with ERR_INVALID_PARAM 401 and drop PAUSE/BUFFERING/STOP!).
    // Control Center / Notification Center stops progress interpolation based on state !== PLAYBACK_STATE_PLAY.
    const statePayload: avSession.AVPlaybackState = {
      state: sessionState(snapshot.phase),
      speed: 1.0,
      position: { elapsedTime: safeElapsed, updateTime: Date.now() },
      loopMode: snapshot.loopMode,
      isFavorite: snapshot.isFavorite
    };
    if (safeDuration > 0) {
      statePayload.duration = safeDuration;
    }
    if (snapshot.bufferedTime !== undefined && Number.isFinite(snapshot.bufferedTime) && snapshot.bufferedTime > 0) {
      statePayload.bufferedTime = Math.round(snapshot.bufferedTime);
    }
    return session.setAVPlaybackState(statePayload);
  }

  private triggerCoverDecodeIfNeeded(snapshot: PlaybackSnapshot): void {
    const coverUrl = snapshot.cover;
    if (!coverUrl || !/^https?:\/\//i.test(coverUrl) || this.closed) {
      return;
    }
    if (this.cachedCoverUrl === coverUrl && this.cachedCoverMap) {
      return;
    }
    const token = ++this.coverFetchToken;
    const targetAsset = songKey(snapshot.song);
    this.decodeCoverToPixelMap(coverUrl).then((pixelMap) => {
      if (!pixelMap) {
        return;
      }
      // Strictly serialize PixelMap swap & old-map release inside the enqueue queue so no concurrent
      // setAVMetadata IPC call ever touches a released PixelMap.
      this.enqueue(async () => {
        if (this.closed || token !== this.coverFetchToken) {
          await pixelMap.release().catch(() => {});
          return;
        }
        const previousMap = this.cachedCoverMap;
        this.cachedCoverUrl = coverUrl;
        this.cachedCoverMap = pixelMap;
        try {
          const latest = this.lastSnapshot;
          if (latest && latest.cover === coverUrl && songKey(latest.song) === targetAsset && this.session) {
            await this.writeMetadata(this.session, latest);
          }
        } finally {
          if (previousMap && previousMap !== pixelMap) {
            await previousMap.release().catch(() => {});
          }
        }
      });
    }).catch(() => {});
  }

  private async decodeCoverToPixelMap(coverUrl: string): Promise<image.PixelMap | undefined> {
    const client = http.createHttp();
    let imageSource: image.ImageSource | undefined = undefined;
    try {
      const response = await client.request(coverUrl, {
        method: http.RequestMethod.GET,
        expectDataType: http.HttpDataType.ARRAY_BUFFER,
        connectTimeout: 5000,
        readTimeout: 6000,
        header: {
          'User-Agent': COVER_FETCH_UA,
          'Accept': 'image/*,*/*;q=0.8'
        }
      });
      if (response.responseCode !== 200 || !(response.result instanceof ArrayBuffer) || response.result.byteLength < 64) {
        return undefined;
      }
      imageSource = image.createImageSource(response.result);
      const pixelMap = await imageSource.createPixelMap({
        desiredSize: { width: COVER_DECODE_SIZE, height: COVER_DECODE_SIZE }
      });
      return pixelMap;
    } catch (_) {
      return undefined;
    } finally {
      if (imageSource) {
        imageSource.release().catch(() => {});
      }
      client.destroy();
    }
  }

  private releaseCachedCover(): void {
    const oldMap = this.cachedCoverMap;
    this.cachedCoverMap = undefined;
    this.cachedCoverUrl = '';
    if (oldMap) {
      oldMap.release().catch(() => {});
    }
  }

  private cancelStopBackgroundTimer(): void {
    if (this.stopBgTimer >= 0) {
      clearTimeout(this.stopBgTimer);
      this.stopBgTimer = -1;
    }
  }

  private scheduleStopBackground(): void {
    if (!this.backgroundActive || this.stopBgTimer >= 0) {
      return;
    }
    this.stopBgTimer = setTimeout(() => {
      this.stopBgTimer = -1;
      const latest = this.lastSnapshot;
      if (latest && isActivePhase(latest.phase)) {
        return;
      }
      this.enqueue(async () => {
        if (this.lastSnapshot && isActivePhase(this.lastSnapshot.phase)) {
          return;
        }
        await this.stopBackground();
        await this.deactivateAudioSession();
      });
    }, BACKGROUND_STOP_GRACE_MS);
  }

  private async ensureBackground(forceRefresh: boolean): Promise<void> {
    if ((!forceRefresh && this.backgroundActive && !this.backgroundSuspended) || !this.launch) {
      return;
    }
    try {
      await backgroundTaskManager.startBackgroundRunning(
        this.context,
        backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK,
        this.launch
      );
      this.backgroundActive = true;
      this.backgroundSuspended = false;
    } catch (error) {
      const bizErr = error as BusinessError;
      hilog.warn(0x0210, TAG, 'startBackgroundRunning code=%{public}d msg=%{public}s',
        bizErr.code ?? -1, bizErr.message || 'unknown');
    }
  }

  private async stopBackground(): Promise<void> {
    if (this.backgroundActive || this.backgroundSuspended) {
      this.backgroundActive = false;
      this.backgroundSuspended = false;
      try {
        await backgroundTaskManager.stopBackgroundRunning(this.context);
      } catch (error) {
        hilog.warn(0x0210, TAG, 'stopBackgroundRunning skipped: %{public}s', (error as Error).message || 'unknown');
      }
    }
  }
}
