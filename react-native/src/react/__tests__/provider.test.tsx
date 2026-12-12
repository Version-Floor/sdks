import { Dimensions, Modal, Platform, StyleSheet, Text, View } from 'react-native';
import { act, fireEvent, render, screen } from '@testing-library/react-native';
import { VersionFloor, internals } from '../../VersionFloor';
import { APP_KEY, ok } from '../../../test/support/fakes';
import { VersionFloorProvider } from '../VersionFloorProvider';
import { useVersionFloor } from '../useVersionFloor';
import { boot, check, mount } from './harness';

const HOST = <Text>host content</Text>;

beforeEach(() => {
  jest.useFakeTimers();
});

afterEach(() => {
  jest.useRealTimers();
  internals.resetForTesting();
  jest.restoreAllMocks();
});

function backRequest(): void {
  const modal = screen.UNSAFE_getByType(Modal as never);
  act(() => {
    (modal.props as { onRequestClose: () => void }).onRequestClose();
  });
}

describe('default screens', () => {
  it('renders the force update screen from the fixture texts', async () => {
    const { transport } = boot();
    transport.script = [ok(200, 'force_update.json')];
    mount(HOST);
    expect(screen.getByText('host content')).toBeTruthy();
    await check();
    expect(screen.getByText('Update required')).toBeTruthy();
    expect(screen.getByText('Please update to continue.')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Update' })).toBeTruthy();
    expect(screen.getByRole('header')).toBeTruthy();
  });

  it('opens the store from the primary button', async () => {
    const { transport, opener } = boot();
    transport.script = [ok(200, 'force_update.json')];
    mount();
    await check();
    await act(async () => {
      fireEvent.press(screen.getByRole('button', { name: 'Update' }));
    });
    expect(opener.open).toHaveBeenCalledWith('https://apps.apple.com/app/id123456789');
    expect(screen.queryByText('https://apps.apple.com/app/id123456789')).toBeNull();
  });

  it('renders the maintenance screen with end time and link', async () => {
    const { transport, opener } = boot();
    transport.script = [ok(200, 'maintenance_with_link.json')];
    mount();
    await check();
    expect(screen.getByText('Down for maintenance')).toBeTruthy();
    expect(screen.getByText('We will be back shortly.')).toBeTruthy();
    expect(screen.getByText(/2026/)).toBeTruthy();
    await act(async () => {
      fireEvent.press(screen.getByRole('button', { name: 'Status page' }));
    });
    expect(opener.open).toHaveBeenCalledWith('https://status.example.com');
  });

  it('renders maintenance without end time or link', async () => {
    const { transport } = boot();
    transport.script = [ok(200, 'maintenance.json')];
    mount();
    await check();
    expect(screen.getByText('Down for maintenance')).toBeTruthy();
    expect(screen.queryByRole('button')).toBeNull();
  });

  it('renders the soft update dialog and dismisses it with the secondary button', async () => {
    const { transport, opener } = boot();
    transport.script = [ok(200, 'soft_update.json')];
    mount(HOST);
    await check();
    expect(screen.getByText('Update available')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Later' })).toBeTruthy();
    await act(async () => {
      fireEvent.press(screen.getByRole('button', { name: 'Update' }));
    });
    expect(opener.open).toHaveBeenCalledTimes(1);
    await act(async () => {
      fireEvent.press(screen.getByRole('button', { name: 'Later' }));
    });
    expect(screen.queryByText('Update available')).toBeNull();
    expect(screen.getByText('host content')).toBeTruthy();
  });

  it('puts an accessibility role and label on every control', async () => {
    const { transport } = boot();
    transport.script = [ok(200, 'soft_update.json')];
    mount();
    await check();
    const buttons = screen.getAllByRole('button');
    expect(buttons).toHaveLength(2);
    for (const b of buttons) {
      expect((b.props as { accessibilityLabel?: string }).accessibilityLabel).toBeTruthy();
    }
    expect(screen.UNSAFE_getAllByProps({ accessibilityViewIsModal: true }).length).toBeGreaterThan(
      0,
    );
    expect(
      screen.UNSAFE_getAllByProps({ accessibilityLabel: 'Update available' }),
    ).not.toHaveLength(0);
  });
});

describe('safe area handling', () => {
  function padStyle() {
    const pad = screen.getByTestId('vf-scrim-pad') as { props: { style: unknown } };
    return StyleSheet.flatten(pad.props.style as never) as Record<string, number>;
  }

  async function showForce(): Promise<void> {
    const { transport } = boot();
    transport.script = [ok(200, 'force_update.json')];
    mount();
    await check();
  }

  afterEach(() => {
    Platform.OS = 'ios';
  });

  it('insets the card vertically on iOS in portrait', async () => {
    await showForce();
    expect(padStyle()).toMatchObject({ paddingTop: 64, paddingBottom: 64 });
  });

  it('insets the card at the sides on iOS in landscape', async () => {
    jest
      .spyOn(Dimensions, 'get')
      .mockReturnValue({ width: 800, height: 400, scale: 2, fontScale: 1 });
    await showForce();
    expect(padStyle()).toMatchObject({ paddingLeft: 64, paddingRight: 64 });
  });

  it('adds a bottom inset for the navigation bar on Android in portrait', async () => {
    Platform.OS = 'android';
    jest
      .spyOn(Dimensions, 'get')
      .mockReturnValue({ width: 400, height: 800, scale: 2, fontScale: 1 });
    await showForce();
    expect(padStyle()).toMatchObject({ padding: 24, paddingBottom: 48 });
    expect(padStyle().paddingLeft).toBeUndefined();
  });

  it('adds side insets for the navigation bar on Android in landscape', async () => {
    Platform.OS = 'android';
    jest
      .spyOn(Dimensions, 'get')
      .mockReturnValue({ width: 800, height: 400, scale: 2, fontScale: 1 });
    await showForce();
    expect(padStyle()).toMatchObject({ paddingLeft: 48, paddingRight: 48 });
  });

  it('tightens the padding and caps title growth at large text sizes', async () => {
    jest
      .spyOn(Dimensions, 'get')
      .mockReturnValue({ width: 375, height: 667, scale: 2, fontScale: 3 });
    await showForce();
    expect(padStyle()).toMatchObject({ padding: 12 });
    const title = screen.UNSAFE_getAllByProps({ accessibilityRole: 'header' })[0];
    expect(
      (title?.props as { maxFontSizeMultiplier?: number }).maxFontSizeMultiplier,
    ).toBeGreaterThanOrEqual(1);
  });
});

describe('render props', () => {
  it('replaces each presentation and passes the decision and actions', async () => {
    const { transport, opener } = boot();
    const seen: unknown[] = [];
    mount(HOST, {
      renderForceUpdate: (d, a) => {
        seen.push(d.status, Object.keys(a).sort());
        return (
          <Text
            onPress={() => void a.openStore()}
          >{`custom force ${d.update?.latestVersion ?? ''}`}</Text>
        );
      },
      renderSoftUpdate: (d) => <Text>{`custom soft ${d.status}`}</Text>,
      renderMaintenance: (d) => <Text>{`custom maintenance ${d.maintenance?.title ?? ''}`}</Text>,
    });
    transport.script = [ok(200, 'force_update.json')];
    await check();
    expect(screen.getByText('custom force 2.1.0')).toBeTruthy();
    expect(screen.queryByText('Update required')).toBeNull();
    expect(seen).toEqual([
      'forceUpdate',
      ['dismissSoftUpdate', 'openMaintenanceLink', 'openStore'],
    ]);
    await act(async () => {
      fireEvent.press(screen.getByText('custom force 2.1.0'));
    });
    expect(opener.open).toHaveBeenCalledTimes(1);
    transport.script = [ok(200, 'soft_update.json')];
    await check();
    expect(screen.getByText('custom soft softUpdate')).toBeTruthy();
    transport.script = [ok(200, 'maintenance.json')];
    await check();
    expect(screen.getByText('custom maintenance Down for maintenance')).toBeTruthy();
  });

  it.each([
    ['force_update.json', 'renderForceUpdate'],
    ['maintenance.json', 'renderMaintenance'],
    ['soft_update.json', 'renderSoftUpdate'],
  ] as const)('draws the custom output of %s with no scrim and no card', async (fixture, prop) => {
    const { transport } = boot();
    mount(HOST, { [prop]: () => <Text>custom output</Text> });
    transport.script = [ok(200, fixture)];
    await check();
    expect(screen.getByText('custom output')).toBeTruthy();
    expect(screen.queryByTestId('vf-scrim')).toBeNull();
    expect(screen.queryByTestId('vf-scrim-pad')).toBeNull();
    const custom = screen.getByTestId('vf-custom') as { props: { accessibilityViewIsModal?: boolean } };
    expect(custom.props.accessibilityViewIsModal).toBe(true);
    const modal = screen.UNSAFE_getByType(Modal as never);
    expect(modal.props).toMatchObject({ transparent: true, visible: true });
  });

  it('keeps back blocked on custom blocking screens and maps it to a dismissal on the soft one', async () => {
    const { transport } = boot();
    mount(HOST, {
      renderForceUpdate: () => <Text>custom force</Text>,
      renderSoftUpdate: () => <Text>custom soft</Text>,
    });
    transport.script = [ok(200, 'force_update.json')];
    await check();
    backRequest();
    expect(screen.getByText('custom force')).toBeTruthy();
    transport.script = [ok(200, 'soft_update.json')];
    await check();
    await act(async () => {
      backRequest();
    });
    expect(screen.queryByText('custom soft')).toBeNull();
  });
});

describe('blocking screens', () => {
  it('stay after a back request and leave when a later check returns another status', async () => {
    const { transport } = boot();
    transport.script = [ok(200, 'force_update.json')];
    mount(HOST);
    await check();
    backRequest();
    expect(screen.getByText('Update required')).toBeTruthy();
    transport.script = [ok(200, 'maintenance.json')];
    await check();
    expect(screen.queryByText('Update required')).toBeNull();
    backRequest();
    expect(screen.getByText('Down for maintenance')).toBeTruthy();
    transport.script = [ok(200, 'ok.json')];
    await check();
    expect(screen.queryByText('Down for maintenance')).toBeNull();
    expect(screen.UNSAFE_queryByType(Modal as never)).toBeNull();
  });

  it.each([
    ['force_update.json', 'Update required'],
    ['maintenance.json', 'Down for maintenance'],
  ])(
    '%s is a transparent dialog over the app and a scrim tap does nothing',
    async (fixture, title) => {
      const { transport } = boot();
      transport.script = [ok(200, fixture)];
      mount(HOST);
      await check();
      const modalProps = screen.UNSAFE_getByType(Modal as never).props as Record<string, unknown>;
      expect(modalProps.transparent).toBe(true);
      expect(modalProps.presentationStyle).toBeUndefined();
      expect(screen.getByText('host content', { includeHiddenElements: true })).toBeTruthy();
      const scrim = screen.getByTestId('vf-scrim');
      expect((scrim.props as { onPress?: unknown }).onPress).toBeUndefined();
      fireEvent.press(scrim);
      backRequest();
      expect(screen.getByText(title)).toBeTruthy();
      expect(screen.queryByRole('button', { name: /close|dismiss/i })).toBeNull();
    },
  );

  it('go away after reset()', async () => {
    const { transport } = boot();
    transport.script = [ok(200, 'force_update.json')];
    mount();
    await check();
    expect(screen.getByText('Update required')).toBeTruthy();
    await act(async () => {
      await VersionFloor.reset();
    });
    expect(screen.queryByText('Update required')).toBeNull();
  });

  it('keeps the force screen and shows the URL as text when opening fails', async () => {
    const { transport, opener, errors } = boot();
    opener.open.mockRejectedValue(new Error('no handler'));
    transport.script = [ok(200, 'force_update.json')];
    mount();
    await check();
    await act(async () => {
      fireEvent.press(screen.getByRole('button', { name: 'Update' }));
    });
    expect(screen.getByText('Update required')).toBeTruthy();
    const url = screen.getByText('https://apps.apple.com/app/id123456789');
    expect((url.props as { selectable?: boolean }).selectable).toBe(true);
    expect(errors).toHaveLength(1);
  });

  it('ignores a failed open that settles after reset()', async () => {
    const { transport, opener } = boot();
    let settle: (v: boolean) => void = () => undefined;
    opener.open.mockReturnValue(new Promise<boolean>((r) => (settle = r)));
    transport.script = [ok(200, 'force_update.json')];
    mount();
    await check();
    await act(async () => {
      fireEvent.press(screen.getByRole('button', { name: 'Update' }));
    });
    await act(async () => {
      await VersionFloor.reset();
    });
    transport.script = [ok(200, 'force_update.json')];
    await check();
    await act(async () => {
      settle(false);
    });
    expect(screen.getByText('Update required')).toBeTruthy();
    expect(screen.queryByText('https://apps.apple.com/app/id123456789')).toBeNull();
  });

  it('shows the URL when the opener resolves false', async () => {
    const { transport, opener } = boot();
    opener.open.mockResolvedValue(false);
    transport.script = [ok(200, 'force_update.json')];
    mount();
    await check();
    await act(async () => {
      fireEvent.press(screen.getByRole('button', { name: 'Update' }));
    });
    expect(screen.getByText('https://apps.apple.com/app/id123456789')).toBeTruthy();
  });
});

describe('soft update dismissal', () => {
  it('stays hidden until reprompt_after_seconds passes, also after a reload', async () => {
    const { transport, clock, storage, appState, opener } = boot();
    transport.script = [ok(200, 'soft_update.json')];
    const view = mount(HOST);
    await check();
    backRequest();
    await act(async () => {
      await Promise.resolve();
    });
    expect(screen.queryByText('Update available')).toBeNull();

    clock.time += 3600 * 1000;
    transport.script = [ok(200, 'soft_update.json')];
    await check();
    expect(screen.queryByText('Update available')).toBeNull();

    view.unmount();
    internals.resetForTesting();
    boot({}, { clock, transport, storage, appState, urlOpener: opener });
    mount(HOST);
    transport.script = [ok(200, 'soft_update.json')];
    await check();
    expect(screen.queryByText('Update available')).toBeNull();

    clock.time += 86400 * 1000;
    transport.script = [ok(200, 'soft_update.json')];
    await check();
    expect(screen.getByText('Update available')).toBeTruthy();
  });

  it('ignores a second back request while the dismissal is running', async () => {
    const { transport } = boot();
    transport.script = [ok(200, 'soft_update.json')];
    mount();
    await check();
    const spy = jest.spyOn(VersionFloor, 'dismissSoftUpdate');
    backRequest();
    backRequest();
    expect(spy).toHaveBeenCalledTimes(1);
    await act(async () => {
      await Promise.resolve();
    });
  });
});

describe('lifecycle', () => {
  it('runs one check when the app becomes active', async () => {
    const { transport, appState } = boot();
    transport.script = [ok(), ok()];
    mount();
    await act(async () => {
      appState.emit('active');
    });
    expect(transport.requests).toHaveLength(0);
    await act(async () => {
      appState.emit('background');
      appState.emit('active');
      await Promise.resolve();
    });
    await act(async () => {
      await jest.advanceTimersByTimeAsync(0);
    });
    expect(transport.requests).toHaveLength(1);
  });

  it('polls only while the maintenance screen is visible and leaves no timer after unmount', async () => {
    const { transport, clock } = boot();
    transport.script = [ok(200, 'maintenance.json')];
    const view = mount(HOST);
    expect(jest.getTimerCount()).toBe(0);
    await check();
    transport.script = [ok(200, 'maintenance.json'), ok(200, 'ok.json')];
    clock.time += 1000;
    await act(async () => {
      await jest.advanceTimersByTimeAsync(60_000);
    });
    expect(transport.requests).toHaveLength(2);
    expect(screen.getByText('Down for maintenance')).toBeTruthy();
    await act(async () => {
      await jest.advanceTimersByTimeAsync(60_000);
    });
    expect(transport.requests).toHaveLength(3);
    expect(screen.queryByText('Down for maintenance')).toBeNull();
    const after = transport.requests.length;
    await act(async () => {
      await jest.advanceTimersByTimeAsync(300_000);
    });
    expect(transport.requests).toHaveLength(after);
    view.unmount();
    expect(jest.getTimerCount()).toBe(0);
  });

  it('clears the poll timer on unmount while maintenance is shown', async () => {
    const { transport } = boot();
    transport.script = [ok(200, 'maintenance.json')];
    const view = mount();
    await check();
    expect(jest.getTimerCount()).toBeGreaterThan(0);
    view.unmount();
    expect(jest.getTimerCount()).toBe(0);
  });

  it('does not poll for the force update screen or while in the background', async () => {
    const { transport, appState } = boot();
    transport.script = [ok(200, 'force_update.json')];
    mount();
    await check();
    expect(jest.getTimerCount()).toBe(0);
    transport.script = [ok(200, 'maintenance.json')];
    await check();
    expect(jest.getTimerCount()).toBeGreaterThan(0);
    await act(async () => {
      appState.emit('background');
    });
    expect(jest.getTimerCount()).toBe(0);
  });
});

describe('holdUntilFirstDecision', () => {
  const holdTree = <Text>host content</Text>;

  it('renders children at once by default', () => {
    boot();
    mount(holdTree);
    expect(screen.getByText('host content')).toBeTruthy();
    expect(screen.queryByTestId('vf-hold')).toBeNull();
  });

  it('shows only an empty view until the first resolution', async () => {
    const { transport } = boot({ holdUntilFirstDecision: true });
    mount(holdTree);
    expect(screen.queryByText('host content')).toBeNull();
    const hold = screen.getByTestId('vf-hold');
    expect(hold.children).toHaveLength(0);
    transport.script = [ok()];
    await check(false);
    expect(screen.getByText('host content')).toBeTruthy();
    expect(screen.queryByTestId('vf-hold')).toBeNull();
    expect(jest.getTimerCount()).toBe(0);
  });

  it('proceeds after 2 seconds when nothing arrived', async () => {
    boot({ holdUntilFirstDecision: true });
    mount(holdTree);
    await act(async () => {
      await jest.advanceTimersByTimeAsync(1999);
    });
    expect(screen.queryByText('host content')).toBeNull();
    await act(async () => {
      await jest.advanceTimersByTimeAsync(1);
    });
    expect(screen.getByText('host content')).toBeTruthy();
  });

  it('uses the theme background while holding and none otherwise', () => {
    boot({ holdUntilFirstDecision: true });
    mount(holdTree, { theme: { colors: { background: '#123456' } } });
    expect(screen.getByTestId('vf-hold')).toHaveStyle({ backgroundColor: '#123456' });
  });

  it('has no fill of its own without a theme background', () => {
    boot({ holdUntilFirstDecision: true });
    mount(holdTree);
    expect(screen.getByTestId('vf-hold')).not.toHaveStyle({ backgroundColor: expect.anything() });
  });

  it('skips the hold when the first decision already arrived', async () => {
    const { transport } = boot({ holdUntilFirstDecision: true });
    transport.script = [ok()];
    await check(false);
    mount(holdTree);
    expect(screen.getByText('host content')).toBeTruthy();
  });
});

describe('configure failure', () => {
  it('is not retried on a later render', () => {
    jest.spyOn(console, 'error').mockImplementation(() => undefined);
    const broken = {
      get logLevel(): never {
        throw new Error('bad options');
      },
    };
    const spy = jest.spyOn(VersionFloor, 'configure');
    const view = mount(HOST, { options: broken });
    expect(spy).toHaveBeenCalledTimes(1);
    expect(internals.isConfigured()).toBe(true);
    view.rerender(
      <VersionFloorProvider appKey={APP_KEY} options={broken}>
        {HOST}
      </VersionFloorProvider>,
    );
    expect(spy).toHaveBeenCalledTimes(1);
  });
});

describe('useVersionFloor', () => {
  function Probe() {
    const { decision } = useVersionFloor();
    return (
      <View testID="probe">
        <Text>{decision.status}</Text>
      </View>
    );
  }

  it('does not throw outside a provider', () => {
    render(<Probe />);
    expect(screen.getByText('ok')).toBeTruthy();
  });

  it('follows the decision inside a provider', async () => {
    const { transport } = boot();
    transport.script = [ok(200, 'force_update.json')];
    mount(<Probe />);
    await check();
    expect(screen.getByText('forceUpdate', { includeHiddenElements: true })).toBeTruthy();
  });
});
