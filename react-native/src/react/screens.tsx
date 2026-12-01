import { useEffect, useRef, useState, type ReactNode } from 'react';
import {
  Image,
  Modal,
  Platform,
  Pressable,
  SafeAreaView,
  ScrollView,
  StatusBar,
  StyleSheet,
  Text,
  View,
  type ModalProps,
  type StyleProp,
  type TextStyle,
} from 'react-native';
import type { Decision } from '../core/models';
import type { ResolvedTheme, VfActions } from './types';

const MIN_TARGET = Platform.OS === 'ios' ? 44 : 48;
// The translucent Android status bar draws over the modal, so content starts below it.
const STATUS_BAR = Platform.OS === 'android' ? (StatusBar.currentHeight ?? 0) : 0;
const ORIENTATIONS: ModalProps['supportedOrientations'] = [
  'portrait',
  'portrait-upside-down',
  'landscape',
  'landscape-left',
  'landscape-right',
];

function noop(): void {
  // Back is ignored on blocking screens.
}

/** Date and time in the device locale and time zone, with no added words. */
export function formatEnd(endsAt: Date): string {
  try {
    return new Intl.DateTimeFormat(undefined, {
      year: 'numeric',
      month: 'short',
      day: 'numeric',
      hour: 'numeric',
      minute: '2-digit',
    }).format(endsAt);
  } catch {
    return endsAt.toLocaleString();
  }
}

function useMounted(): { current: boolean } {
  const mounted = useRef(true);
  useEffect(() => {
    mounted.current = true;
    return () => {
      mounted.current = false;
    };
  }, []);
  return mounted;
}

interface ButtonProps {
  label: string;
  onPress: () => void;
  theme: ResolvedTheme;
  primary?: boolean;
}

function Button({ label, onPress, theme, primary = true }: ButtonProps) {
  const font: StyleProp<TextStyle> = theme.fonts.button ? { fontFamily: theme.fonts.button } : null;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      onPress={onPress}
      style={[styles.button, primary ? { backgroundColor: theme.accent } : null]}
    >
      <Text style={[styles.buttonText, { color: primary ? theme.onAccent : theme.accent }, font]}>
        {label}
      </Text>
    </Pressable>
  );
}

interface FrameProps {
  theme: ResolvedTheme;
  title: string;
  message: string;
  children?: ReactNode;
}

/** Scrollable column shared by the three default screens. */
function Content({ theme, title, message, children }: FrameProps) {
  const titleFont = theme.fonts.title ? { fontFamily: theme.fonts.title } : null;
  const bodyFont = theme.fonts.body ? { fontFamily: theme.fonts.body } : null;
  return (
    <>
      {theme.logo !== undefined ? (
        <Image source={theme.logo} style={styles.logo} resizeMode="contain" accessible={false} />
      ) : null}
      <Text
        accessibilityRole="header"
        accessibilityLiveRegion="polite"
        style={[styles.title, { color: theme.text }, titleFont]}
      >
        {title}
      </Text>
      <Text style={[styles.message, { color: theme.text }, bodyFont]}>{message}</Text>
      {children}
    </>
  );
}

/** Dim layer. iOS needs the safe area; Android does not, and SafeAreaView is deprecated from RN 0.81. */
function Scrim({ children }: { children: ReactNode }) {
  const Safe = Platform.OS === 'ios' ? SafeAreaView : View;
  return (
    <View accessibilityViewIsModal style={styles.dim} testID="vf-scrim">
      <Safe style={styles.fill}>
        <View style={styles.scrim}>{children}</View>
      </Safe>
    </View>
  );
}

interface CardModalProps {
  theme: ResolvedTheme;
  onRequestClose: () => void;
  label?: string | undefined;
  children: ReactNode;
}

/** Centered card over a dim scrim; the app stays visible behind. Long content scrolls inside the card. */
function CardModal({ theme, onRequestClose, label, children }: CardModalProps) {
  return (
    <Modal
      visible
      transparent
      animationType="fade"
      statusBarTranslucent
      supportedOrientations={ORIENTATIONS}
      onRequestClose={onRequestClose}
    >
      <Scrim>
        <View
          accessibilityLabel={label}
          style={[styles.card, { backgroundColor: theme.background }]}
        >
          <ScrollView
            bounces={false}
            keyboardShouldPersistTaps="handled"
            contentContainerStyle={styles.cardScroll}
          >
            {children}
          </ScrollView>
        </View>
      </Scrim>
    </Modal>
  );
}

function Blocking({
  theme,
  label,
  children,
}: {
  theme: ResolvedTheme;
  label?: string | undefined;
  children: ReactNode;
}) {
  return (
    <CardModal theme={theme} label={label} onRequestClose={noop}>
      {children}
    </CardModal>
  );
}

export function ForceUpdateBlock({
  decision,
  actions,
  theme,
  render,
}: {
  decision: Decision;
  actions: VfActions;
  theme: ResolvedTheme;
  render?: (decision: Decision, actions: VfActions) => ReactNode;
}) {
  const [failed, setFailed] = useState(false);
  const mounted = useMounted();
  const update = decision.update;
  if (render) return <Blocking theme={theme}>{render(decision, actions)}</Blocking>;
  if (!update) return null;
  const open = () => {
    void actions
      .openStore()
      .catch(() => false)
      .then((opened) => {
        if (mounted.current) setFailed(!opened);
      });
  };
  const bodyFont = theme.fonts.body ? { fontFamily: theme.fonts.body } : null;
  return (
    <Blocking theme={theme} label={update.title}>
      <Content theme={theme} title={update.title} message={update.message}>
        <Button label={update.primaryLabel ?? update.title} onPress={open} theme={theme} />
        {failed ? (
          <Text
            selectable
            accessibilityLabel={update.storeUrl}
            style={[styles.url, { color: theme.text }, bodyFont]}
          >
            {update.storeUrl}
          </Text>
        ) : null}
      </Content>
    </Blocking>
  );
}

export function MaintenanceBlock({
  decision,
  actions,
  theme,
  render,
}: {
  decision: Decision;
  actions: VfActions;
  theme: ResolvedTheme;
  render?: (decision: Decision, actions: VfActions) => ReactNode;
}) {
  const maintenance = decision.maintenance;
  if (render) return <Blocking theme={theme}>{render(decision, actions)}</Blocking>;
  if (!maintenance) return null;
  const { endsAt, link } = maintenance;
  const bodyFont = theme.fonts.body ? { fontFamily: theme.fonts.body } : null;
  return (
    <Blocking theme={theme} label={maintenance.title}>
      <Content theme={theme} title={maintenance.title} message={maintenance.message}>
        {endsAt ? (
          <Text style={[styles.end, { color: theme.text }, bodyFont]}>{formatEnd(endsAt)}</Text>
        ) : null}
        {link ? (
          <Button
            label={link.label}
            onPress={() => {
              void actions.openMaintenanceLink();
            }}
            theme={theme}
          />
        ) : null}
      </Content>
    </Blocking>
  );
}

export function SoftUpdateDialog({
  decision,
  actions,
  theme,
  render,
  onBack,
}: {
  decision: Decision;
  actions: VfActions;
  theme: ResolvedTheme;
  render?: (decision: Decision, actions: VfActions) => ReactNode;
  onBack: () => void;
}) {
  const update = decision.update;
  if (!render && !update) return null;
  return (
    <CardModal theme={theme} label={update?.title} onRequestClose={onBack}>
      {render ? (
        render(decision, actions)
      ) : update ? (
        <Content theme={theme} title={update.title} message={update.message}>
          <Button
            label={update.primaryLabel ?? update.title}
            onPress={() => {
              void actions.openStore();
            }}
            theme={theme}
          />
          {update.secondaryLabel ? (
            <Button label={update.secondaryLabel} onPress={onBack} theme={theme} primary={false} />
          ) : null}
        </Content>
      ) : null}
    </CardModal>
  );
}

const styles = StyleSheet.create({
  logo: { alignSelf: 'center', width: 192, height: 64, marginBottom: 24 },
  title: { fontSize: 24, fontWeight: '600', textAlign: 'center' },
  message: { fontSize: 16, lineHeight: 24, textAlign: 'center', marginTop: 16, marginBottom: 32 },
  end: { fontSize: 16, textAlign: 'center', marginBottom: 32 },
  url: { fontSize: 14, textAlign: 'center', marginTop: 16 },
  button: {
    minHeight: MIN_TARGET,
    minWidth: MIN_TARGET,
    borderRadius: 8,
    paddingHorizontal: 16,
    paddingVertical: 12,
    marginBottom: 8,
    alignItems: 'center',
    justifyContent: 'center',
  },
  buttonText: { fontSize: 16, fontWeight: '600', textAlign: 'center' },
  fill: { flex: 1 },
  dim: { flex: 1, backgroundColor: 'rgba(0,0,0,0.54)' },
  scrim: {
    flex: 1,
    alignItems: 'center',
    justifyContent: 'center',
    padding: 24,
    paddingTop: 24 + STATUS_BAR,
  },
  card: { width: '100%', maxWidth: 400, maxHeight: '100%', borderRadius: 16, overflow: 'hidden' },
  cardScroll: { padding: 24 },
});
