import { existsSync } from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

/** Files the server hands out as they are: the standard help videos. Served at /media/. */
export const MEDIA_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../media');

/** The standard video for a built-in help guide, if one ships with the server. */
export function standardHelpVideo(slug: string): string | null {
  return existsSync(path.join(MEDIA_DIR, 'help', `${slug}.mp4`)) ? `/media/help/${slug}.mp4` : null;
}
