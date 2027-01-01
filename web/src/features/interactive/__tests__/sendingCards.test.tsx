import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { ReactElement } from 'react';
import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { GiveCardWidget, LedgerCard, ListCard, PollCard, WheelCard } from '../InteractiveCards';
import { DeviceNotVerifiedError } from '@/matrix/client';
import type { CardState } from '@/domain/interactive/card';
import type { LedgerState } from '@/domain/interactive/ledger';
import type { ListState } from '@/domain/interactive/list';
import type { PollState } from '@/domain/interactive/poll';
import type { WheelState } from '@/domain/interactive/wheel';

const { sendCustomEvent } = vi.hoisted(() => ({
  sendCustomEvent: vi.fn(async (_roomId: string, _eventType: string, _content: Record<string, unknown>) => '$sent'),
}));
vi.mock('@/matrix/client', async (original) => ({
  ...(await original<typeof import('@/matrix/client')>()),
  haloMatrix: { sendCustomEvent, getClient: () => null },
}));

const ROOM = '!r:s';
const ME = '@me:s';
const LOCAL_ID = '~!r:s:m1.1';
const SERVER_ID = '$root';

const poll = (eventId: string): PollState => ({
  eventId,
  creator: ME,
  question: 'Lunch?',
  kind: 'disclosed',
  maxSelections: 1,
  answers: [
    { id: 'a', text: 'Ramen' },
    { id: 'b', text: 'Curry' },
  ],
  votesByUser: new Map(),
  voteCounts: new Map(),
  totalVoters: 0,
  ended: false,
});

const list = (eventId: string): ListState => ({
  eventId,
  title: 'Shopping',
  mode: 'checklist',
  creator: ME,
  closed: false,
  items: [{ id: 'i1', text: 'Milk', creator: ME, checked: false }],
  usedIds: new Set(['i1']),
});

const ledger = (eventId: string): LedgerState => ({
  eventId,
  title: 'Trip',
  currency: 'JPY',
  creator: ME,
  entries: [
    {
      kind: 'expense',
      id: 'e1',
      payer: ME,
      amountMinor: 1000,
      description: 'Taxi',
      split: { type: 'equal', between: [ME, '@bob:s'] },
      addedBy: ME,
      timestamp: 1,
      voided: false,
    },
  ],
  balances: new Map([[ME, 500], ['@bob:s', -500]]),
  transfers: [{ from: '@bob:s', to: ME, amountMinor: 500 }],
});

const wheel = (eventId: string): WheelState => ({
  eventId,
  title: 'Who pays',
  creator: ME,
  items: [
    { id: 'w1', label: 'Alice', weight: 1, lose: false },
    { id: 'w2', label: 'Bob', weight: 1, lose: false },
  ],
  spins: [],
  playsByUser: new Map(),
  rejectedOpIds: new Set(),
});

const card = (eventId: string): CardState => ({
  eventId,
  cardId: 'card-0001',
  template: 'gift',
  category: 'gift',
  title: 'Coffee',
  art: { template: 'gift' },
  issuer: ME,
  recipient: '@bob:s',
  issuedAt: 1,
  phase: 'issued',
  history: [],
});

const click = (name: string | RegExp) => () => {
  fireEvent.click(screen.getByRole('button', { name }));
};

/** Every action that points at the card's own message. */
const actions: Array<{ name: string; show: (eventId: string) => ReactElement; act: () => void }> = [
  { name: 'vote in a poll', show: (id) => <PollCard roomId={ROOM} poll={poll(id)} myUserId={ME} />, act: click(/Ramen/) },
  { name: 'end a poll', show: (id) => <PollCard roomId={ROOM} poll={poll(id)} myUserId={ME} />, act: click('End poll') },
  {
    name: 'check a list item',
    show: (id) => <ListCard roomId={ROOM} list={list(id)} myUserId={ME} />,
    act: () => fireEvent.click(screen.getAllByRole('button')[0]!),
  },
  {
    name: 'add a list item',
    show: (id) => <ListCard roomId={ROOM} list={list(id)} myUserId={ME} />,
    act: () => {
      const input = screen.getByPlaceholderText('Add item…');
      fireEvent.change(input, { target: { value: 'Eggs' } });
      fireEvent.keyDown(input, { key: 'Enter' });
    },
  },
  { name: 'remove a list item', show: (id) => <ListCard roomId={ROOM} list={list(id)} myUserId={ME} />, act: click('Remove item') },
  {
    name: 'edit a list item',
    show: (id) => <ListCard roomId={ROOM} list={list(id)} myUserId={ME} />,
    act: () => {
      click('Edit item')();
      const text = screen.queryByPlaceholderText('Item text');
      if (!text) return;
      fireEvent.change(text, { target: { value: 'Oat milk' } });
      click('Save')();
    },
  },
  { name: 'close a list', show: (id) => <ListCard roomId={ROOM} list={list(id)} myUserId={ME} />, act: click('Close list') },
  {
    name: 'add an expense',
    show: (id) => <LedgerCard roomId={ROOM} ledger={ledger(id)} myUserId={ME} roomMembers={['@bob:s']} />,
    act: () => {
      click('Add Expense')();
      const description = screen.queryByPlaceholderText(/Description/);
      if (!description) return;
      fireEvent.change(description, { target: { value: 'Ramen' } });
      fireEvent.change(screen.getByPlaceholderText(/Amount/), { target: { value: '1500' } });
      click('Add')();
    },
  },
  {
    name: 'void an expense',
    show: (id) => <LedgerCard roomId={ROOM} ledger={ledger(id)} myUserId={ME} roomMembers={['@bob:s']} />,
    act: () => fireEvent.click(screen.getByTitle('Void entry')),
  },
  {
    name: 'mark a transfer paid',
    show: (id) => <LedgerCard roomId={ROOM} ledger={ledger(id)} myUserId={ME} roomMembers={['@bob:s']} />,
    act: click('Mark paid'),
  },
  { name: 'spin a wheel', show: (id) => <WheelCard roomId={ROOM} wheel={wheel(id)} myUserId={ME} />, act: click(/Spin|Confirming/) },
  { name: 'cancel a gift card', show: (id) => <GiveCardWidget roomId={ROOM} card={card(id)} myUserId={ME} />, act: click('Cancel') },
];

// The SDK refuses an event that points at a temporary id, so such an action would be lost.
describe('actions on a card whose own message is still sending', () => {
  beforeEach(() => {
    sendCustomEvent.mockClear();
    vi.spyOn(window, 'confirm').mockReturnValue(true);
  });
  afterEach(() => vi.restoreAllMocks());

  it.each(actions)('can $name only once the server has the message', async ({ show, act }) => {
    const { unmount } = render(show(LOCAL_ID));
    act();
    expect(sendCustomEvent).not.toHaveBeenCalled();

    unmount();
    render(show(SERVER_ID));
    act();
    await waitFor(() => expect(sendCustomEvent).toHaveBeenCalledTimes(1));
    expect(sendCustomEvent.mock.calls[0]![2]['m.relates_to']).toMatchObject({ event_id: SERVER_ID });
  });

  it('starts no draft that would be lost when the id changes', () => {
    render(
      <>
        <ListCard roomId={ROOM} list={list(LOCAL_ID)} myUserId={ME} />
        <LedgerCard roomId={ROOM} ledger={ledger(LOCAL_ID)} myUserId={ME} roomMembers={[]} />
      </>,
    );
    expect(screen.getByPlaceholderText('Add item…')).toBeDisabled();
    expect(screen.getByRole('button', { name: 'Add Expense' })).toBeDisabled();
  });

  it('turns the poll buttons off and on again with the id', () => {
    const { rerender } = render(<PollCard roomId={ROOM} poll={poll(LOCAL_ID)} myUserId={ME} />);
    expect(screen.getByRole('button', { name: /Ramen/ })).toBeDisabled();
    expect(screen.getByRole('button', { name: 'End poll' })).toBeDisabled();

    rerender(<PollCard roomId={ROOM} poll={poll(SERVER_ID)} myUserId={ME} />);
    expect(screen.getByRole('button', { name: /Ramen/ })).toBeEnabled();
    expect(screen.getByRole('button', { name: 'End poll' })).toBeEnabled();
  });
});

describe('an action that fails to send', () => {
  beforeEach(() => {
    sendCustomEvent.mockReset().mockResolvedValue('$sent');
    vi.spyOn(window, 'confirm').mockReturnValue(true);
  });
  afterEach(() => vi.restoreAllMocks());

  it.each(actions)('says so when it is to $name, until it works', async ({ show, act }) => {
    sendCustomEvent.mockRejectedValueOnce(new Error('fetch failed'));
    render(show(SERVER_ID));
    act();
    expect(await screen.findByRole('alert')).toHaveTextContent('Not sent. Try again.');

    cleanup();
    render(show(SERVER_ID));
    act();
    await waitFor(() => expect(sendCustomEvent).toHaveBeenCalledTimes(2));
    expect(screen.queryByRole('alert')).not.toBeInTheDocument();
  });

  it('clears the error when the next try works', async () => {
    sendCustomEvent.mockRejectedValueOnce(new Error('fetch failed'));
    render(<PollCard roomId={ROOM} poll={poll(SERVER_ID)} myUserId={ME} />);
    click(/Ramen/)();
    await screen.findByRole('alert');
    click(/Ramen/)();
    await waitFor(() => expect(screen.queryByRole('alert')).not.toBeInTheDocument());
    expect(sendCustomEvent).toHaveBeenCalledTimes(2);
  });

  it('keeps what was typed', async () => {
    sendCustomEvent.mockRejectedValueOnce(new Error('fetch failed'));
    render(<ListCard roomId={ROOM} list={list(SERVER_ID)} myUserId={ME} />);
    const input = screen.getByPlaceholderText('Add item…');
    fireEvent.change(input, { target: { value: 'Eggs' } });
    fireEvent.keyDown(input, { key: 'Enter' });
    await screen.findByRole('alert');
    expect(input).toHaveValue('Eggs');
  });

  it('says why when this device is not verified', async () => {
    sendCustomEvent.mockRejectedValueOnce(new DeviceNotVerifiedError());
    render(<ListCard roomId={ROOM} list={list(SERVER_ID)} myUserId={ME} />);
    click('Close list')();
    expect(await screen.findByRole('alert')).toHaveTextContent(new DeviceNotVerifiedError().message);
  });

  it("shows in a card's details too, and keeps the note", async () => {
    sendCustomEvent.mockRejectedValueOnce(new Error('fetch failed'));
    render(<GiveCardWidget roomId={ROOM} card={card(SERVER_ID)} myUserId={ME} />);
    fireEvent.click(screen.getByText('Coffee'));
    const details = within(await screen.findByRole('dialog'));
    const note = details.getByPlaceholderText(/Optional note/);
    fireEvent.change(note, { target: { value: 'Sorry' } });
    fireEvent.click(details.getByRole('button', { name: 'Cancel Card' }));
    expect(await details.findByRole('alert')).toHaveTextContent('Not sent. Try again.');
    expect(note).toHaveValue('Sorry');
  });
});
