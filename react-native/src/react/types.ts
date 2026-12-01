import type { ReactNode } from 'react';
import type { ImageSourcePropType } from 'react-native';
import type { Decision } from '../core/models';

/** What a screen can do. Each call settles without throwing. */
export interface VfActions {
  /** Resolves false when the store could not be opened. */
  openStore(): Promise<boolean>;
  /** Hides the soft update and remembers the dismissal. */
  dismissSoftUpdate(): Promise<void>;
  /** Resolves false when the link could not be opened. */
  openMaintenanceLink(): Promise<boolean>;
}

/** Builds the content of one state in place of the default. */
export type VfRenderScreen = (decision: Decision, actions: VfActions) => ReactNode;

export interface VfColors {
  background?: string;
  text?: string;
  accent?: string;
  onAccent?: string;
}

export interface VfFonts {
  title?: string;
  body?: string;
  button?: string;
}

/** Look of the default screens. Anything left out follows the color scheme. */
export interface VfTheme {
  colors?: VfColors;
  fonts?: VfFonts;
  logo?: ImageSourcePropType;
}

export interface ResolvedTheme {
  background: string;
  text: string;
  accent: string;
  onAccent: string;
  fonts: VfFonts;
  logo?: ImageSourcePropType;
}
