import { useMemo, useSyncExternalStore } from 'react';
import { VersionFloor } from '../VersionFloor';
import type { CheckOptions, Decision } from '../core/models';
import type { VfActions } from './types';

export interface UseVersionFloor extends VfActions {
  decision: Decision;
  check(options?: CheckOptions): Promise<Decision>;
  reset(): Promise<void>;
}

const actions: VfActions & Pick<UseVersionFloor, 'check' | 'reset'> = {
  check: (options) => VersionFloor.check(options),
  openStore: () => VersionFloor.openStore(),
  dismissSoftUpdate: () => VersionFloor.dismissSoftUpdate(),
  openMaintenanceLink: () => VersionFloor.openMaintenanceLink(),
  reset: () => VersionFloor.reset(),
};

const subscribe = (listener: (decision: Decision) => void) => VersionFloor.subscribe(listener);
const getDecision = () => VersionFloor.getDecision();

/** The current decision and the actions. Works without a provider (the decision stays `ok`). */
export function useVersionFloor(): UseVersionFloor {
  const decision = useSyncExternalStore(subscribe, getDecision, getDecision);
  return useMemo(() => ({ decision, ...actions }), [decision]);
}
