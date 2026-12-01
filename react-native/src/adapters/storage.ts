import type { Reporter, Storage } from '../core/interfaces';
import { loadAsyncStorage } from './optional';

export class MemoryStorage implements Storage {
  readonly data = new Map<string, string>();

  read(key: string): Promise<string | null> {
    return Promise.resolve(this.data.get(key) ?? null);
  }

  write(key: string, value: string): Promise<void> {
    this.data.set(key, value);
    return Promise.resolve();
  }

  remove(key: string): Promise<void> {
    this.data.delete(key);
    return Promise.resolve();
  }
}

interface AsyncStorageLike {
  getItem(key: string): Promise<string | null>;
  setItem(key: string, value: string): Promise<void>;
  removeItem(key: string): Promise<void>;
}

function isAsyncStorage(v: unknown): v is AsyncStorageLike {
  if (typeof v !== 'object' && typeof v !== 'function') return false;
  if (v === null) return false;
  const o = v as Record<string, unknown>;
  return (
    typeof o['getItem'] === 'function' &&
    typeof o['setItem'] === 'function' &&
    typeof o['removeItem'] === 'function'
  );
}

/** Finds the AsyncStorage object in a module namespace (default export, named export or itself). */
export function pickAsyncStorage(mod: unknown): AsyncStorageLike | undefined {
  if (mod === undefined || mod === null) return undefined;
  const o = mod as Record<string, unknown>;
  for (const candidate of [o['default'], o['AsyncStorage'], mod]) {
    if (isAsyncStorage(candidate)) return candidate;
  }
  return undefined;
}

export class AsyncStorageAdapter implements Storage {
  constructor(private readonly store: AsyncStorageLike) {}

  read(key: string): Promise<string | null> {
    return this.store.getItem(key);
  }

  write(key: string, value: string): Promise<void> {
    return this.store.setItem(key, value);
  }

  remove(key: string): Promise<void> {
    return this.store.removeItem(key);
  }
}

/** AsyncStorage when installed, otherwise memory with one developer warning. */
export function resolveStorage(reporter: Reporter): Storage {
  const found = pickAsyncStorage(loadAsyncStorage());
  if (found) return new AsyncStorageAdapter(found);
  reporter.log(
    'warning',
    'No persistent storage found (install @react-native-async-storage/async-storage); using memory only',
  );
  return new MemoryStorage();
}

/** Resolves the real storage on first use, so `configure` loads nothing. */
export class LazyStorage implements Storage {
  private target: Storage | undefined;

  constructor(private readonly resolve: () => Storage) {}

  private get store(): Storage {
    return (this.target ??= this.resolve());
  }

  read(key: string): Promise<string | null> {
    return this.store.read(key);
  }

  write(key: string, value: string): Promise<void> {
    return this.store.write(key, value);
  }

  remove(key: string): Promise<void> {
    return this.store.remove(key);
  }
}
