import { useState } from 'react';
import { act, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { beforeEach, describe, expect, it, vi } from 'vitest';
import { haloMatrix } from '@/matrix/client';
import { IdentityError, type IdentityErrorCode } from '@/matrix/identity';
import { IdentitySetupDialog } from './IdentitySetupDialog';

const KEY = 'EsT4 key';
const onChanged = vi.fn();
const setUp = vi.spyOn(haloMatrix, 'setUpIdentity');
const state = vi.spyOn(haloMatrix, 'identityState');
const createKey = vi.spyOn(haloMatrix, 'createRecoveryKey');

function Harness() {
  const [open, setOpen] = useState(true);
  return (
    <>
      <button onClick={() => setOpen(true)}>Open</button>
      <IdentitySetupDialog open={open} onOpenChange={setOpen} onChanged={onChanged} />
    </>
  );
}

const button = (name: string) => screen.getByRole('button', { name });
const press = (name: string) => userEvent.click(button(name));

async function showKey() {
  render(<Harness />);
  expect(await screen.findByLabelText('Recovery key')).toHaveTextContent(KEY);
}

beforeEach(() => {
  onChanged.mockReset();
  setUp.mockReset().mockResolvedValue();
  state.mockReset().mockResolvedValue('none');
  createKey.mockReset().mockResolvedValue(KEY);
});

describe('IdentitySetupDialog', () => {
  it('creates the identity with the shown key once it was copied', async () => {
    await showKey();
    expect(setUp).not.toHaveBeenCalled();
    userEvent.setup();
    await press('Copy');
    expect(await navigator.clipboard.readText()).toBe(KEY);
    await press('I’ve saved it');
    expect(await screen.findByRole('heading')).toHaveTextContent('This browser is verified');
    expect(setUp).toHaveBeenCalledExactlyOnceWith(KEY, expect.any(Function));
    expect(onChanged).toHaveBeenCalledOnce();
    expect(screen.queryByText(KEY)).not.toBeInTheDocument();
  });

  it('offers the key as a file', async () => {
    let file: Blob | undefined;
    URL.createObjectURL = (blob) => { file = blob as Blob; return 'blob:key'; };
    const click = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => {});
    await showKey();
    await press('Download');
    expect(await file!.text()).toContain(KEY);
    expect(click).toHaveBeenCalledOnce();
    await press('I’ve saved it');
    expect(setUp).toHaveBeenCalledOnce();
    click.mockRestore();
  });

  it('warns before going on with a key that was neither copied, selected nor downloaded', async () => {
    await showKey();
    await press('I’ve saved it');
    expect(screen.getByRole('heading')).toHaveTextContent('Did you save the key?');
    expect(setUp).not.toHaveBeenCalled();
    await press('Go back');
    expect(screen.getByLabelText('Recovery key')).toHaveTextContent(KEY);
    await userEvent.click(screen.getByLabelText('Recovery key'));
    await press('I’ve saved it');
    expect(setUp).toHaveBeenCalledOnce();
  });

  it('changes nothing when closed before the key is confirmed, and makes a new key next time', async () => {
    await showKey();
    await press('Close');
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    expect(setUp).not.toHaveBeenCalled();
    createKey.mockResolvedValue('EsT5 other');
    await press('Open');
    expect(await screen.findByText('EsT5 other')).toBeInTheDocument();
  });

  it('makes no key for an account that already has an identity', async () => {
    state.mockResolvedValue('set');
    render(<Harness />);
    expect(await screen.findByRole('alert')).toHaveTextContent('This account already has an identity or a recovery key, so nothing was changed.');
    expect(createKey).not.toHaveBeenCalled();
    expect(screen.queryByRole('button', { name: 'Try again' })).not.toBeInTheDocument();
  });

  it('checks again after the server couldn’t be reached', async () => {
    state.mockRejectedValueOnce(new IdentityError('offline'));
    render(<Harness />);
    expect(await screen.findByRole('alert')).toHaveTextContent('Couldn’t reach the server. Try again.');
    await press('Try again');
    expect(await screen.findByLabelText('Recovery key')).toHaveTextContent(KEY);
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
  });

  it('stays open while it works', async () => {
    let finish = () => {};
    setUp.mockImplementation(() => new Promise((resolve) => { finish = resolve; }));
    await showKey();
    await userEvent.click(screen.getByLabelText('Recovery key'));
    await press('I’ve saved it');
    expect(screen.getByRole('status')).toHaveTextContent('Setting up…');
    await press('Close');
    await userEvent.keyboard('{Escape}');
    expect(screen.getByRole('status')).toHaveTextContent('Setting up…');
    await act(async () => finish());
    await press('Done');
    expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
  });

  it('asks for the password when the server does, and says when it was wrong', async () => {
    const answers: Array<string | null> = [];
    setUp.mockImplementation(async (_, requestPassword) => {
      answers.push(await requestPassword(false), await requestPassword(true));
    });
    await showKey();
    await userEvent.click(screen.getByLabelText('Recovery key'));
    await press('I’ve saved it');
    await userEvent.type(await screen.findByLabelText('Account password'), 'first{Enter}');
    expect(await screen.findByRole('alert')).toHaveTextContent('That password isn’t right. Try again.');
    expect(screen.getByLabelText('Account password')).toHaveValue('');
    await userEvent.type(screen.getByLabelText('Account password'), 'second');
    await press('Continue');
    expect(await screen.findByRole('heading')).toHaveTextContent('This browser is verified');
    expect(answers).toEqual(['first', 'second']);
  });

  it.each(['Cancel', 'Close'])('gives up when the password is refused with %s', async (name) => {
    let given: string | null | undefined;
    setUp.mockImplementation(async (_, requestPassword) => {
      given = await requestPassword(false);
      throw new IdentityError('cancelled');
    });
    await showKey();
    await userEvent.click(screen.getByLabelText('Recovery key'));
    await press('I’ve saved it');
    await screen.findByLabelText('Account password');
    await press(name);
    await waitFor(() => expect(onChanged).toHaveBeenCalledOnce());
    expect(given).toBeNull();
    if (name === 'Close') expect(screen.queryByRole('dialog')).not.toBeInTheDocument();
    else expect(screen.getByRole('alert')).toHaveTextContent('Setup was cancelled. This browser isn’t verified yet.');
  });

  it('keeps the saved key for another try after a failure', async () => {
    setUp.mockRejectedValueOnce(new IdentityError('offline'));
    await showKey();
    await userEvent.click(screen.getByLabelText('Recovery key'));
    await press('I’ve saved it');
    expect(await screen.findByRole('alert')).toHaveTextContent('Couldn’t reach the server. Try again.');
    await press('Try again');
    expect(await screen.findByRole('heading')).toHaveTextContent('This browser is verified');
    expect(setUp.mock.calls.map(([key]) => key)).toEqual([KEY, KEY]);
    expect(createKey).toHaveBeenCalledOnce();
  });

  it.each<[IdentityErrorCode, string]>([
    ['exists', 'This account already has an identity or a recovery key'],
    ['unsupportedAuth', 'Set up the recovery key in Halo on iPhone.'],
  ])('stops for good on %s', async (code, text) => {
    setUp.mockRejectedValue(new IdentityError(code));
    await showKey();
    await userEvent.click(screen.getByLabelText('Recovery key'));
    await press('I’ve saved it');
    expect(await screen.findByRole('alert')).toHaveTextContent(text);
    expect(screen.queryByText(KEY)).not.toBeInTheDocument();
    expect(screen.queryByRole('button', { name: 'Try again' })).not.toBeInTheDocument();
  });
});
