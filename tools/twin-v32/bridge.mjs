// Only the configured local frontend or the viewer's own origin can send motion.
import {parseMotion} from './motion.mjs';
export function parentOriginFor(viewerOrigin, explicit, referrer) {
  const allowed = new Set([viewerOrigin, 'http://localhost:8081', 'http://127.0.0.1:8081']);
  try {
    const url = new URL(explicit || referrer);
    if (explicit && explicit !== url.origin) return null;
    return allowed.has(url.origin) ? url.origin : null;
  } catch (_) { return null; }
}
export function createReceiver({origin, parent, receive}) {
  let lastPayload = null;
  return event => {
    if (!origin || event.origin !== origin || event.source !== parent ||
        typeof event.data !== 'string' || event.data.length > 5000000) return 'ignored';
    if (event.data === lastPayload) return 'duplicate';
    let payload;
    try { payload = JSON.parse(event.data); } catch (_) { return 'invalid-json'; }
    if (!payload || payload.type !== 'neurotwin-motion') return 'ignored';
    const motion = parseMotion(payload.motion);
    const status = payload.motion == null ? 'empty' : motion ? 'accepted' : 'invalid-motion';
    receive(payload, motion, status);
    lastPayload = event.data;
    return status;
  };
}
