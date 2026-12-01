import type { ReactNode } from 'react';
import { AppState } from 'react-native';
import { act, render } from '@testing-library/react-native';
import { MemoryStorage } from '../../adapters/storage';
import type { AppStateSource, Dependencies } from '../../core/interfaces';
import type { Options } from '../../core/models';
import { VersionFloor, internals } from '../../VersionFloor';
import { APP_KEY, ScriptedTransport, VirtualClock } from '../../../test/support/fakes';
import { VersionFloorProvider, type VersionFloorProviderProps } from '../VersionFloorProvider';

export class FakeAppState implements AppStateSource {
  currentState = 'active';
  private listeners: ((state: string) => void)[] = [];
  removed = 0;

  addEventListener(_type: 'change', listener: (state: string) => void) {
    this.listeners.push(listener);
    return {
      remove: () => {
        this.removed += 1;
        this.listeners = this.listeners.filter((l) => l !== listener);
      },
    };
  }

  emit(state: string): void {
    this.currentState = state;
    for (const l of [...this.listeners]) l(state);
  }
}

export interface Boot {
  clock: VirtualClock;
  transport: ScriptedTransport;
  storage: MemoryStorage;
  appState: FakeAppState;
  opener: { open: jest.Mock<Promise<boolean>, [string]> };
  errors: unknown[];
}

export function boot(options: Options = {}, extra: Dependencies = {}): Boot {
  const clock = new VirtualClock();
  const transport = new ScriptedTransport();
  const storage = new MemoryStorage();
  const appState = new FakeAppState();
  const opener = { open: jest.fn<Promise<boolean>, [string]>(() => Promise.resolve(true)) };
  const errors: unknown[] = [];
  jest
    .spyOn(AppState, 'addEventListener')
    .mockImplementation(((_type: string, listener: (state: string) => void) =>
      appState.addEventListener('change', listener)) as never);
  internals.configureWith(
    APP_KEY,
    { autoCheck: false, logLevel: 'none', onError: (e) => errors.push(e), ...options },
    {
      clock,
      transport,
      storage,
      appState,
      urlOpener: opener,
      environment: () => ({ platform: 'ios', appVersion: '1.0.0', buildNumber: '7', locale: 'en-US' }),
      ...extra,
    },
  );
  return { clock, transport, storage, appState, opener, errors };
}

export function mount(children: ReactNode = null, props: Partial<VersionFloorProviderProps> = {}) {
  return render(
    <VersionFloorProvider appKey={APP_KEY} {...props}>
      {children}
    </VersionFloorProvider>,
  );
}

export async function check(force = true): Promise<void> {
  await act(async () => {
    await VersionFloor.check({ force });
  });
}
