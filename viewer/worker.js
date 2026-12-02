import { request } from './generated/moonnav.mjs';

self.onmessage = event => {
  const { id, payload } = event.data;
  try {
    const result = JSON.parse(request(JSON.stringify(payload)));
    self.postMessage({ id, result });
  } catch (error) {
    self.postMessage({ id, result: { ok: false, error: String(error.message || error) } });
  }
};
