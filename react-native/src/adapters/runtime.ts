import type { Clock, Transport, TransportRequest, TransportResult } from '../core/interfaces';

export const systemClock: Clock = {
  now: () => Date.now(),
  delay: (ms) =>
    new Promise<void>((resolve) => {
      setTimeout(resolve, ms);
    }),
};

/** `fetch` with an AbortController timeout covering the headers and the body. */
export class FetchTransport implements Transport {
  async get(request: TransportRequest): Promise<TransportResult> {
    const controller = new AbortController();
    const state = { timedOut: false };
    const timer = setTimeout(() => {
      state.timedOut = true;
      controller.abort();
    }, request.timeoutMs);
    try {
      const response = await fetch(request.url, {
        method: 'GET',
        headers: request.headers,
        signal: controller.signal,
      });
      const body = await response.text();
      return { type: 'response', status: response.status, body };
    } catch (cause) {
      return state.timedOut ? { type: 'timeout' } : { type: 'network_error', cause };
    } finally {
      clearTimeout(timer);
    }
  }
}
