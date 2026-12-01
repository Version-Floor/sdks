import { useColorScheme } from 'react-native';
import type { ResolvedTheme, VfTheme } from './types';

const LIGHT = { background: '#FFFFFF', text: '#111111', accent: '#0A5BD3', onAccent: '#FFFFFF' };
const DARK = { background: '#121212', text: '#F2F2F2', accent: '#8AB4FF', onAccent: '#0B1220' };

export function resolveTheme(theme: VfTheme | undefined, scheme: string | null | undefined): ResolvedTheme {
  const base = scheme === 'dark' ? DARK : LIGHT;
  const colors = theme?.colors;
  const resolved: ResolvedTheme = {
    background: colors?.background ?? base.background,
    text: colors?.text ?? base.text,
    accent: colors?.accent ?? base.accent,
    onAccent: colors?.onAccent ?? base.onAccent,
    fonts: theme?.fonts ?? {},
  };
  if (theme?.logo !== undefined) resolved.logo = theme.logo;
  return resolved;
}

export function useResolvedTheme(theme: VfTheme | undefined): ResolvedTheme {
  return resolveTheme(theme, useColorScheme());
}
