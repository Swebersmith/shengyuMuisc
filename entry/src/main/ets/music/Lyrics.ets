export interface LyricLine {
  time: number;
  text: string;
  translation: string;
}

function readLrc(body: string): LyricLine[] {
  const offsetTag = /\[offset:\s*([+-]?\d+)\s*\]/i.exec(body);
  const offset: number = offsetTag ? Number(offsetTag[1]) : 0;
  const lines: LyricLine[] = [];
  for (const row of body.split(/\r?\n/)) {
    const tag = /\[(\d+):(\d{1,2})(?:[.:](\d{1,3}))?\]/g;
    const lyric: string = row.replace(tag, '').trim();
    if (lyric.length === 0) {
      continue;
    }
    let match: RegExpExecArray | null = tag.exec(row);
    while (match !== null) {
      const time = Number(match[1]) * 60000 + Number(match[2]) * 1000 +
        Number((match[3] ?? '').padEnd(3, '0')) + offset;
      lines.push({ time: Math.max(time, 0), text: lyric, translation: '' });
      match = tag.exec(row);
    }
  }
  return lines.sort((a, b) => a.time - b.time);
}

export function parseLyrics(original: string, translated: string): LyricLine[] {
  const lines = readLrc(original);
  const translations = readLrc(translated);
  if (lines.length === 0) {
    return translations;
  }
  let index = 0;
  for (const line of lines) {
    while (index + 1 < translations.length &&
      Math.abs(translations[index + 1].time - line.time) < Math.abs(translations[index].time - line.time)) {
      index++;
    }
    if (index < translations.length && Math.abs(translations[index].time - line.time) <= 150 &&
      translations[index].text !== line.text) {
      line.translation = translations[index].text;
    }
  }
  return lines;
}

export function activeLyric(lines: LyricLine[], time: number): number {
  let start = 0;
  let end = lines.length;
  while (start < end) {
    const mid = Math.floor((start + end) / 2);
    if (lines[mid].time <= time) {
      start = mid + 1;
    } else {
      end = mid;
    }
  }
  return start - 1;
}

export function toLrc(lines: LyricLine[]): string {
  return lines.map((line) => {
    const minutes = Math.floor(line.time / 60000).toString().padStart(2, '0');
    const seconds = ((line.time % 60000) / 1000).toFixed(2).padStart(5, '0');
    return '[' + minutes + ':' + seconds + ']' + line.text;
  }).join('\r\n');
}
