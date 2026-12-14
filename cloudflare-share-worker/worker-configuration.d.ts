// Run `npm run types` (`wrangler types`) after changing bindings in wrangler.jsonc.
interface Env {
  SHARE_BASE_URL?: string;
  REPO_URL?: string;
  BACKUP_AUDIO_API?: string;
  SHARE_KV?: KVNamespace;
}
