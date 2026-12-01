import { AppState, Linking } from 'react-native';
import type { AppStateSource, UrlOpener } from '../core/interfaces';

/** `Linking.openURL` without `canOpenURL`; a rejection reaches the caller, which reports it. */
export const linkingOpener: UrlOpener = {
  async open(url) {
    await Linking.openURL(url);
    return true;
  },
};

export function appStateSource(): AppStateSource {
  return AppState;
}
