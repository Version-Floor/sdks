import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react';
import { AppState, StyleSheet, View } from 'react-native';
import { VersionFloor, internals } from '../VersionFloor';
import type { VfActions } from './types';
import type { Options } from '../core/models';
import { ForceUpdateBlock, MaintenanceBlock, SoftUpdateDialog } from './screens';
import { useResolvedTheme } from './theme';
import type { VfRenderScreen, VfTheme } from './types';
import { useVersionFloor } from './useVersionFloor';

const HOLD_CAP_MS = 2000;

const ACTIONS: VfActions = {
  openStore: () => VersionFloor.openStore(),
  dismissSoftUpdate: () => VersionFloor.dismissSoftUpdate(),
  openMaintenanceLink: () => VersionFloor.openMaintenanceLink(),
};

export interface VersionFloorProviderProps {
  appKey: string;
  options?: Options;
  theme?: VfTheme;
  renderForceUpdate?: VfRenderScreen;
  renderSoftUpdate?: VfRenderScreen;
  renderMaintenance?: VfRenderScreen;
  children?: ReactNode;
}

/** True while the app is in the background; `inactive` still counts as foreground. */
function useBackgrounded(): boolean {
  const [background, setBackground] = useState(AppState.currentState === 'background');
  useEffect(() => {
    const subscription = AppState.addEventListener('change', (state) => {
      setBackground(state === 'background');
    });
    return () => {
      subscription.remove();
    };
  }, []);
  return background;
}

/** Draws the force update, maintenance and soft update screens over the app. */
export function VersionFloorProvider({
  appKey,
  options,
  theme,
  renderForceUpdate,
  renderSoftUpdate,
  renderMaintenance,
  children,
}: VersionFloorProviderProps) {
  if (!internals.isConfigured()) VersionFloor.configure(appKey, options);
  const { decision } = useVersionFloor();
  const resolved = useResolvedTheme(theme);
  const background = useBackgrounded();
  const [holding, setHolding] = useState(
    () => VersionFloor.holdUntilFirstDecision && !VersionFloor.firstResolved,
  );
  const dismissing = useRef(false);
  const mounted = useRef(true);

  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);

  useEffect(() => {
    if (!holding) return;
    const release = () => {
      setHolding(false);
    };
    const timer = setTimeout(release, HOLD_CAP_MS);
    const unsubscribe = VersionFloor.subscribe(release);
    if (VersionFloor.firstResolved) release();
    return () => {
      clearTimeout(timer);
      unsubscribe();
    };
  }, [holding]);

  const forceVisible = decision.status === 'forceUpdate' && decision.update !== undefined;
  const maintenanceVisible = decision.status === 'maintenance' && decision.maintenance !== undefined;
  const softVisible =
    decision.status === 'softUpdate' && decision.shouldPrompt && decision.update !== undefined;
  const ttl = VersionFloor.cacheTtlSeconds;
  const polling = maintenanceVisible && !background && ttl !== undefined && ttl > 0;

  useEffect(() => {
    if (!polling) return;
    const timer = setInterval(() => {
      void VersionFloor.check({ force: true });
    }, ttl * 1000);
    return () => {
      clearInterval(timer);
    };
  }, [polling, ttl]);

  const onSoftBack = useCallback(() => {
    if (dismissing.current) return;
    dismissing.current = true;
    void VersionFloor.dismissSoftUpdate().finally(() => {
      if (mounted.current) dismissing.current = false;
    });
  }, []);

  if (holding) {
    const fill = theme?.colors?.background === undefined ? null : { backgroundColor: theme.colors.background };
    return <View testID="vf-hold" style={[styles.fill, fill]} />;
  }

  const inert = forceVisible || maintenanceVisible || softVisible;
  return (
    <>
      <View
        style={styles.fill}
        accessibilityElementsHidden={inert}
        importantForAccessibility={inert ? 'no-hide-descendants' : 'auto'}
      >
        {children}
      </View>
      {forceVisible ? (
        <ForceUpdateBlock
          decision={decision}
          actions={ACTIONS}
          theme={resolved}
          {...(renderForceUpdate ? { render: renderForceUpdate } : {})}
        />
      ) : maintenanceVisible ? (
        <MaintenanceBlock
          decision={decision}
          actions={ACTIONS}
          theme={resolved}
          {...(renderMaintenance ? { render: renderMaintenance } : {})}
        />
      ) : softVisible ? (
        <SoftUpdateDialog
          decision={decision}
          actions={ACTIONS}
          theme={resolved}
          onBack={onSoftBack}
          {...(renderSoftUpdate ? { render: renderSoftUpdate } : {})}
        />
      ) : null}
    </>
  );
}

const styles = StyleSheet.create({ fill: { flex: 1 } });
