import { useEffect, useState, type FormEvent } from 'react';
import { X } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Input } from '@/components/ui/input';
import { parseGlobalNotificationDefaults, type GlobalNotificationDefaults } from '@/domain/notificationRules';
import { haloMatrix } from '@/matrix/client';
import { fetchPushRules, setGlobalMentionRule, setGlobalNotificationDefault } from '@/matrix/notifications';
import { failure, success, type Notice } from './notice';
import { NoticeText, SettingsGroup, SettingsSelect, SettingsSwitch } from './SettingsControls';

const MAX_KEYWORDS = 25;

function keywordRequest(word: string, init: { method: 'PUT' | 'DELETE'; body?: string }): Promise<Response> {
  const client = haloMatrix.getClient();
  if (!client) throw new Error('Halo isn’t connected.');
  const token = client.getAccessToken();
  const headers: Record<string, string> = token ? { Authorization: `Bearer ${token}` } : {};
  if (init.body) headers['Content-Type'] = 'application/json';
  return fetch(`${client.getHomeserverUrl().replace(/\/+$/, '')}/_matrix/client/v3/pushrules/global/content/${encodeURIComponent(word)}`, { ...init, headers });
}

async function refusal(resp: Response, fallback: string): Promise<Error> {
  const body = (await resp.json().catch(() => ({}))) as { error?: string };
  return new Error(body.error || `${fallback} (${resp.status}).`);
}

export function NotificationsPage() {
  const [rules, setRules] = useState<'loading' | 'failed' | GlobalNotificationDefaults>('loading');
  const [keywords, setKeywords] = useState<string[]>([]);
  const [draft, setDraft] = useState('');
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState<Notice | null>(null);

  useEffect(() => {
    let active = true;
    // Async, so that a missing session is a rejection too.
    void (async () => {
      const client = haloMatrix.getClient();
      if (!client) throw new Error('Halo isn’t connected.');
      return fetchPushRules(client);
    })().then(
      (doc) => {
        if (!active) return;
        setRules(parseGlobalNotificationDefaults(doc));
        setKeywords(
          (doc.global?.content ?? [])
            .filter((rule) => !rule.default && rule.enabled !== false && typeof rule.pattern === 'string')
            .map((rule) => rule.pattern!),
        );
      },
      () => {
        if (active) setRules('failed');
      },
    );
    return () => {
      active = false;
    };
  }, []);

  /** Shown as changed only once the server has agreed. */
  async function change(save: () => Promise<unknown>, done: Notice | null, fallback: string) {
    setBusy(true);
    setNotice(null);
    try {
      await save();
      setNotice(done);
    } catch (err) {
      setNotice(failure(err, fallback));
    } finally {
      setBusy(false);
    }
  }

  function client() {
    const connected = haloMatrix.getClient();
    if (!connected) throw new Error('Halo isn’t connected.');
    return connected;
  }

  function addKeyword(event: FormEvent) {
    event.preventDefault();
    const word = draft.trim();
    if (!word || word.length > 64 || /[*?]/.test(word)) {
      setNotice({ ok: false, text: 'A keyword has 1 to 64 characters, without * or ?.' });
    } else if (keywords.some((k) => k.toLowerCase() === word.toLowerCase())) {
      setNotice({ ok: false, text: 'That keyword is already on the list.' });
    } else if (keywords.length >= MAX_KEYWORDS) {
      setNotice({ ok: false, text: `You can have up to ${MAX_KEYWORDS} keywords.` });
    } else {
      void change(
        async () => {
          const resp = await keywordRequest(word, {
            method: 'PUT',
            body: JSON.stringify({ pattern: word, actions: ['notify', { set_tweak: 'sound', value: 'default' }, { set_tweak: 'highlight' }] }),
          });
          if (!resp.ok) throw await refusal(resp, 'Could not add keyword');
          setKeywords((prev) => [...prev, word]);
          setDraft('');
        },
        null,
        'Could not add keyword.',
      );
    }
  }

  function removeKeyword(word: string) {
    void change(
      async () => {
        const resp = await keywordRequest(word, { method: 'DELETE' });
        if (!resp.ok) throw await refusal(resp, 'Could not remove keyword');
        setKeywords((prev) => prev.filter((k) => k !== word));
      },
      null,
      'Could not remove keyword.',
    );
  }

  if (rules === 'loading') return <p role="status" className="px-4 text-sm text-[var(--halo-text-secondary)]">Loading your notification settings…</p>;
  if (rules === 'failed') {
    return <NoticeText notice={{ ok: false, text: 'Your notification settings couldn’t be loaded. Open Settings again to retry.' }} />;
  }

  const defaultRow = (target: 'directChats' | 'groupChats', label: string) => (
    <SettingsSelect
      label={label}
      disabled={busy}
      value={rules[target] ?? ''}
      onChange={(value) => {
        if (value !== 'allMessages' && value !== 'mentionsAndKeywords') return;
        void change(
          async () => {
            await setGlobalNotificationDefault(client(), target, value);
            setRules({ ...rules, [target]: value });
          },
          success('Notification default updated.'),
          'Could not update notification default.',
        );
      }}
    >
      <option value="" disabled>Custom</option>
      <option value="allMessages">All messages</option>
      <option value="mentionsAndKeywords">Mentions &amp; keywords</option>
    </SettingsSelect>
  );

  const mentionRow = (target: 'userMentions' | 'roomMentions', label: string) =>
    rules[target] !== null && (
      <SettingsSwitch
        label={label}
        disabled={busy}
        checked={rules[target]}
        onChange={(enabled) =>
          void change(
            async () => {
              await setGlobalMentionRule(client(), target, enabled);
              setRules({ ...rules, [target]: enabled });
            },
            success('Mention rule updated.'),
            'Could not update mention rule.',
          )
        }
      />
    );

  return (
    <>
      <SettingsGroup title="Notify me about" note="For chats without a setting of their own, on all your devices.">
        {defaultRow('directChats', 'Direct chats')}
        {defaultRow('groupChats', 'Group chats')}
      </SettingsGroup>
      {(rules.userMentions !== null || rules.roomMentions !== null) && (
        <SettingsGroup title="Mentions">
          {mentionRow('userMentions', 'When someone mentions me')}
          {mentionRow('roomMentions', 'When someone mentions @room')}
        </SettingsGroup>
      )}
      <SettingsGroup title={`Keywords (${keywords.length} of ${MAX_KEYWORDS})`} note="You’re notified when a message contains one of these words.">
        <form onSubmit={addKeyword} className="flex items-center gap-2 px-4 py-2.5">
          <Input value={draft} onChange={(e) => setDraft(e.target.value)} placeholder="Add a keyword" aria-label="Add a keyword" className="bg-[var(--halo-bg-primary)]" />
          <Button type="submit" size="compact" variant="secondary" disabled={busy || !draft.trim()}>Add</Button>
        </form>
        {keywords.length > 0 && (
          <ul className="flex flex-wrap gap-2 px-4 py-3">
            {keywords.map((word) => (
              <li key={word} className="inline-flex max-w-full items-center rounded-full bg-[var(--halo-paper-own-card)] pl-3.5 text-sm">
                <span className="truncate">{word}</span>
                <button
                  type="button"
                  disabled={busy}
                  aria-label={`Remove ${word}`}
                  onClick={() => removeKeyword(word)}
                  className="flex h-9 w-9 cursor-pointer items-center justify-center rounded-full hover:text-[var(--halo-danger)] disabled:cursor-default"
                >
                  <X className="h-4 w-4" />
                </button>
              </li>
            ))}
          </ul>
        )}
      </SettingsGroup>
      <NoticeText notice={notice} />
    </>
  );
}
