import { useEffect, useRef, useState, type ReactNode } from 'react';
import {
  Image,
  Modal,
  Platform,
  Pressable,
  ScrollView,
  StatusBar,
  StyleSheet,
  Text,
  View,
  useWindowDimensions,
  type ModalProps,
  type StyleProp,
  type TextStyle,
} from 'react-native';
import type { Decision } from '../core/models';
import type { ResolvedTheme, VfActions } from './types';

const MIN_TARGET = Platform.OS === 'ios' ? 44 : 48;
// The translucent Android status bar draws over the modal, so content starts below it.
// Largest iPhone safe inset (top 62 pt, sides 62 pt in landscape), rounded up.
const IOS_INSET = 64;
// The Modal draws behind a 3-button navigation bar (48 dp): bottom in portrait, sides in landscape.
const ANDROID_NAV_INSET = 48;
const STATUS_BAR = Platform.OS === 'android' ? (StatusBar.currentHeight ?? 0) : 0;
const ORIENTATIONS: ModalProps['supportedOrientations'] = [
  'portrait',
  'portrait-upside-down',
  'landscape',
  'landscape-left',
  'landscape-right',
];

const CHAR_EM = 0.62;
const LARGE_TEXT = 1.5;

interface Metrics {
  large: boolean;
  scrimPad: number;
  cardPad: number;
  buttonPad: number;
  inner: number;
}

/** Tighter padding at large text sizes and the width left for text inside the card. */
function useMetrics(): Metrics {
  const { width, height, fontScale } = useWindowDimensions();
  const large = fontScale >= LARGE_TEXT;
  const scrimPad = large ? 12 : 24;
  const cardPad = large ? 16 : 24;
  const buttonPad = large ? 8 : 16;
  const sides = width > height ? 2 * (Platform.OS === 'ios' ? IOS_INSET : ANDROID_NAV_INSET) : 0;
  const card = Math.min(400, width - 2 * scrimPad - sides);
  return { large, scrimPad, cardPad, buttonPad, inner: card - 2 * cardPad };
}

/** Largest font multiplier at which the longest word still fits one line, so words never break. */
function fitMultiplier(text: string, size: number, width: number): number | undefined {
  const longest = Math.max(0, ...text.split(/\s+/).map((w) => Array.from(w).length));
  return longest === 0 ? undefined : Math.max(1, width / (longest * size * CHAR_EM));
}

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
  const metrics = useMetrics();
  const font: StyleProp<TextStyle> = theme.fonts.button ? { fontFamily: theme.fonts.button } : null;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      onPress={onPress}
      style={[
        styles.button,
        { paddingHorizontal: metrics.buttonPad },
        primary ? { backgroundColor: theme.accent } : null,
      ]}
    >
      <Text
        maxFontSizeMultiplier={fitMultiplier(label, 16, metrics.inner - 2 * metrics.buttonPad)}
        style={[styles.buttonText, { color: primary ? theme.onAccent : theme.accent }, font]}
      >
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
  const metrics = useMetrics();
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
        maxFontSizeMultiplier={fitMultiplier(title, 24, metrics.inner)}
        style={[styles.title, { color: theme.text }, titleFont]}
      >
        {title}
      </Text>
      <Text
        maxFontSizeMultiplier={fitMultiplier(message, 16, metrics.inner)}
        style={[styles.message, { color: theme.text }, bodyFont]}
      >
        {message}
      </Text>
      {children}
    </>
  );
}

/** Dim layer. A fixed inset keeps the card clear of the notch, home indicator and Android navigation bar. */
function Scrim({ children }: { children: ReactNode }) {
  const { width, height } = useWindowDimensions();
  const metrics = useMetrics();
  const landscape = width > height;
  const inset =
    Platform.OS === 'ios'
      ? landscape
        ? { paddingLeft: IOS_INSET, paddingRight: IOS_INSET }
        : { paddingTop: IOS_INSET, paddingBottom: IOS_INSET }
      : landscape
        ? { paddingLeft: ANDROID_NAV_INSET, paddingRight: ANDROID_NAV_INSET }
        : { paddingBottom: ANDROID_NAV_INSET };
  return (
    <View accessibilityViewIsModal style={styles.dim} testID="vf-scrim">
      <View
        style={[
          styles.scrim,
          { padding: metrics.scrimPad, paddingTop: metrics.scrimPad + STATUS_BAR },
          inset,
        ]}
        testID="vf-scrim-pad"
      >
        {children}
      </View>
    </View>
  );
}

/** Transparent full-screen Modal that hosts a default card or a custom presentation. */
function PresentationModal({
  onRequestClose,
  children,
}: {
  onRequestClose: () => void;
  children: ReactNode;
}) {
  return (
    <Modal
      visible
      transparent
      animationType="fade"
      statusBarTranslucent
      navigationBarTranslucent
      supportedOrientations={ORIENTATIONS}
      onRequestClose={onRequestClose}
    >
      {children}
    </Modal>
  );
}

/** A custom builder replaces the whole presentation: no scrim and no card are drawn around it. */
function CustomModal({
  onRequestClose,
  children,
}: {
  onRequestClose: () => void;
  children: ReactNode;
}) {
  return (
    <PresentationModal onRequestClose={onRequestClose}>
      <View accessibilityViewIsModal style={styles.fill} testID="vf-custom">
        {children}
      </View>
    </PresentationModal>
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
  const { cardPad } = useMetrics();
  return (
    <PresentationModal onRequestClose={onRequestClose}>
      <Scrim>
        <View
          accessibilityLabel={label}
          style={[styles.card, { backgroundColor: theme.background }]}
        >
          <ScrollView
            bounces={false}
            keyboardShouldPersistTaps="handled"
            contentContainerStyle={{ padding: cardPad }}
          >
            {children}
          </ScrollView>
        </View>
      </Scrim>
    </PresentationModal>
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
  if (render) return <CustomModal onRequestClose={noop}>{render(decision, actions)}</CustomModal>;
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
  if (render) return <CustomModal onRequestClose={noop}>{render(decision, actions)}</CustomModal>;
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
  if (render) return <CustomModal onRequestClose={onBack}>{render(decision, actions)}</CustomModal>;
  if (!update) return null;
  return (
    <CardModal theme={theme} label={update.title} onRequestClose={onBack}>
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
    paddingVertical: 12,
    marginBottom: 8,
    alignItems: 'center',
    justifyContent: 'center',
  },
  buttonText: { fontSize: 16, fontWeight: '600', textAlign: 'center' },
  fill: { flex: 1 },
  dim: { flex: 1, backgroundColor: 'rgba(0,0,0,0.54)' },
  scrim: { flex: 1, alignItems: 'center', justifyContent: 'center' },
  card: { width: '100%', maxWidth: 400, maxHeight: '100%', borderRadius: 16, overflow: 'hidden' },
});
