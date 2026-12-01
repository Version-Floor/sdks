import { FetchTransport, systemClock } from '../src/adapters/runtime';
import { DecisionClient, normalizeOsVersion } from '../src/core/client';
import type { RequestKey } from '../src/core/models';
import pkg from '../package.json';
import { APP_KEY, fixtureBody } from './support/fakes';

const KEY: RequestKey = { appKey: APP_KEY, platform: 'ios', version: '1.2.3', build: '45' };

type FetchMock = jest.Mock<Promise<Response>, [string, RequestInit]>;

function res(status: number, body = fixtureBody('ok.json')): Promise<Response> {
  return Promise.resolve({ status, text: () => Promise.resolve(body) } as unknown as Response);
}

function setup(fetchImpl: (url: string, init: RequestInit) => Promise<Response>) {
  const fetchMock: FetchMock = jest.fn(fetchImpl);
  (globalThis as { fetch: unknown }).fetch = fetchMock;
  const client = new DecisionClient(new FetchTransport(), systemClock, 'https://check.example.test/', 5000);
  return { fetchMock, client };
}

function abortable(init: RequestInit): Promise<Response> {
  return new Promise((_resolve, reject) => {
    init.signal?.addEventListener('abort', () => {
      reject(new Error('aborted'));
    });
  });
}

beforeEach(() => {
  jest.useFakeTimers();
});

afterEach(() => {
  jest.useRealTimers();
});

describe('request shape', () => {
  it('sends the documented path, query and one custom header', async () => {
    const { fetchMock, client } = setup(() => res(200));
    const outcome = await client.fetch(KEY, 'tr-TR', '17.4');
    expect(outcome.response?.status).toBe('ok');
    const [url, init] = fetchMock.mock.calls[0]!;
    expect(url).toBe(
      `https://check.example.test/v1/apps/${APP_KEY}/decision?platform=ios&version=1.2.3&build=45&locale=tr-TR&os_version=17.4`,
    );
    expect(init.method).toBe('GET');
    expect(init.headers).toEqual({ 'X-VersionFloor-SDK': `react-native/${pkg.version}` });
  });

  it('omits build and locale when absent and encodes values raw', async () => {
    const { fetchMock, client } = setup(() => res(200));
    await client.fetch({ appKey: APP_KEY, platform: 'android', version: '1 2' }, undefined, 'a b&c');
    expect(fetchMock.mock.calls[0]![0]).toMatch(/decision\?platform=android&version=1%202&os_version=a%20b%26c$/);
  });

  it('trims, cuts at 32 characters and omits a missing os_version', () => {
    expect(normalizeOsVersion('  17.4 ')).toBe('17.4');
    expect(normalizeOsVersion('x'.repeat(40))).toBe('x'.repeat(32));
    expect(normalizeOsVersion('')).toBeUndefined();
    expect(normalizeOsVersion('   ')).toBeUndefined();
    expect(normalizeOsVersion(undefined)).toBeUndefined();
    expect(normalizeOsVersion(14)).toBeUndefined();
  });
});

describe('retry', () => {
  it.each([500, 503])('retries once after 500 ms on %i, then succeeds', async (status) => {
    let call = 0;
    const { fetchMock, client } = setup(() => res(call++ === 0 ? status : 200));
    const pending = client.fetch(KEY);
    await jest.advanceTimersByTimeAsync(499);
    expect(fetchMock).toHaveBeenCalledTimes(1);
    await jest.advanceTimersByTimeAsync(1);
    expect((await pending).response?.status).toBe('ok');
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it('gives up after exactly one retry on 5xx', async () => {
    const { fetchMock, client } = setup(() => res(502));
    const pending = client.fetch(KEY);
    await jest.advanceTimersByTimeAsync(5000);
    expect((await pending).error).toBeDefined();
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it('retries once on a network error', async () => {
    const { fetchMock, client } = setup(() => Promise.reject(new Error('offline')));
    const pending = client.fetch(KEY);
    await jest.advanceTimersByTimeAsync(600);
    expect((await pending).error).toBeDefined();
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it('aborts at the timeout and retries once as a network error', async () => {
    const { fetchMock, client } = setup((_url, init) => abortable(init));
    const pending = client.fetch(KEY);
    await jest.advanceTimersByTimeAsync(4999);
    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(fetchMock.mock.calls[0]![1].signal?.aborted).toBe(false);
    await jest.advanceTimersByTimeAsync(1);
    expect(fetchMock.mock.calls[0]![1].signal?.aborted).toBe(true);
    await jest.advanceTimersByTimeAsync(500);
    expect(fetchMock).toHaveBeenCalledTimes(2);
    await jest.advanceTimersByTimeAsync(5000);
    expect((await pending).error).toBeDefined();
    expect(fetchMock).toHaveBeenCalledTimes(2);
  });

  it.each([400, 404, 429])('does not retry on %i', async (status) => {
    const { fetchMock, client } = setup(() => res(status));
    const outcome = await client.fetch(KEY);
    expect(outcome.error).toBeDefined();
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });

  it('does not retry an invalid 200 body', async () => {
    const { fetchMock, client } = setup(() => res(200, 'not json'));
    expect((await client.fetch(KEY)).error).toBeDefined();
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });
});
