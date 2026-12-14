import { media } from '@kit.MediaKit';
import { audio } from '@kit.AudioKit';

export enum PlayPhase {
  Idle,
  Loading,
  Playing,
  Paused,
  Ended,
  Error
}

export class Player {
  private player?: media.AVPlayer;
  private request: number = 0;
  private startHook?: () => Promise<void>;
  private starting: boolean = false;
  private interruptedBySystem: boolean = false;
  private ticker: number = -1;

  private stopTicker(): void {
    if (this.ticker >= 0) {
      clearInterval(this.ticker);
      this.ticker = -1;
    }
  }

  async load(url: string, status: (phase: PlayPhase) => void, time: (position: number) => void,
    duration: (length: number) => void, beforePlay: () => Promise<void>, seekDone: (position: number) => void):
    Promise<void> {
    this.clear();
    const request = this.request;
    const player = await media.createAVPlayer();
    if (request !== this.request) {
      await this.release(player);
      return;
    }
    this.player = player;
    this.startHook = beforePlay;
    let lastDuration = 0;
    const reportDuration = (length: number): void => {
      if (Number.isFinite(length) && length > 0 && length !== lastDuration) {
        lastDuration = length;
        duration(length);
      }
    };
    const startTicker = (): void => {
      this.stopTicker();
      this.ticker = setInterval(() => {
        if (this.player !== player) {
          this.stopTicker();
          return;
        }
        if (player.state === 'playing') {
          reportDuration(player.duration);
          if (Number.isFinite(player.currentTime) && player.currentTime >= 0) {
            time(player.currentTime);
          }
        }
      }, 250);
    };
    const fail = (): void => {
      if (this.player === player) {
        this.clear();
        status(PlayPhase.Error);
      }
    };
    player.on('error', fail);
    player.on('timeUpdate', (position) => {
      if (this.player === player) {
        reportDuration(player.duration);
        time(position);
      }
    });
    player.on('durationUpdate', (length) => {
      if (this.player === player) {
        reportDuration(length);
      }
    });
    player.on('seekDone', (position) => {
      if (this.player === player) {
        reportDuration(player.duration);
        seekDone(position);
      }
    });
    player.on('audioInterrupt', (info: audio.InterruptEvent) => {
      if (this.player !== player) {
        return;
      }
      if (info.forceType === audio.InterruptForceType.INTERRUPT_FORCE) {
        if (info.hintType === audio.InterruptHint.INTERRUPT_HINT_PAUSE ||
          info.hintType === audio.InterruptHint.INTERRUPT_HINT_STOP) {
          this.interruptedBySystem = info.hintType === audio.InterruptHint.INTERRUPT_HINT_PAUSE;
          if (player.state === 'playing') {
            player.pause().catch(() => {});
          }
        }
      } else if (info.forceType === audio.InterruptForceType.INTERRUPT_SHARE) {
        if (info.hintType === audio.InterruptHint.INTERRUPT_HINT_RESUME && this.interruptedBySystem) {
          this.interruptedBySystem = false;
          this.resume().catch(() => {});
        }
      }
    });
    player.on('stateChange', (state) => {
      if (this.player !== player) {
        return;
      }
      switch (state) {
        case 'initialized':
          player.audioRendererInfo = { usage: audio.StreamUsage.STREAM_USAGE_MUSIC, rendererFlags: 0 };
          player.prepare().catch(fail);
          break;
        case 'prepared':
          reportDuration(player.duration);
          this.resume().catch(fail);
          break;
        case 'playing':
          this.interruptedBySystem = false;
          reportDuration(player.duration);
          startTicker();
          status(PlayPhase.Playing);
          break;
        case 'paused':
          this.stopTicker();
          if (Number.isFinite(player.currentTime) && player.currentTime >= 0) {
            time(player.currentTime);
          }
          status(PlayPhase.Paused);
          break;
        case 'completed':
          this.stopTicker();
          if (lastDuration > 0) {
            time(lastDuration);
          }
          status(PlayPhase.Ended);
          break;
        case 'error':
          fail();
          break;
      }
    });
    try {
      player.url = url;
    } catch (_) {
      fail();
    }
  }

  isPlaying(): boolean {
    return this.player?.state === 'playing';
  }

  canResume(): boolean {
    const state = this.player?.state;
    return state === 'prepared' || state === 'paused' || state === 'completed';
  }

  async toggle(): Promise<void> {
    if (this.player?.state === 'playing') {
      await this.pause();
    } else {
      await this.resume();
    }
  }

  async pause(): Promise<boolean> {
    this.interruptedBySystem = false;
    if (this.player?.state === 'playing') {
      await this.player.pause();
      return true;
    }
    return false;
  }

  async resume(): Promise<void> {
    this.interruptedBySystem = false;
    const player = this.player;
    if (!player || this.starting ||
      (player.state !== 'prepared' && player.state !== 'paused' && player.state !== 'completed')) {
      return;
    }
    this.starting = true;
    try {
      await this.startHook?.();
      if (player === this.player) {
        await player.play();
      }
    } finally {
      if (player === this.player) {
        this.starting = false;
      }
    }
  }

  seek(position: number): void {
    const player = this.player;
    if (player && (player.state === 'playing' || player.state === 'paused' || player.state === 'completed')) {
      player.seek(Math.round(position), media.SeekMode.SEEK_CLOSEST);
    }
  }

  clear(): void {
    this.request++;
    this.stopTicker();
    const player = this.player;
    this.player = undefined;
    this.startHook = undefined;
    this.starting = false;
    this.interruptedBySystem = false;
    if (player) {
      this.release(player);
    }
  }

  private async release(player: media.AVPlayer): Promise<void> {
    try {
      await player.release();
    } catch (_) {
      // The media service can release its resources before the app receives an error event.
    }
  }
}
