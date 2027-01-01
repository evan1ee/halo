import { useEffect, useState } from 'react';
import { HaloStorage } from '@/storage/haloDb';
import { useAuthStore } from '@/stores/authStore';
import { success, type Notice } from './notice';
import { NoticeText, SettingsAction, SettingsGroup, SettingsRow, SettingsSwitch } from './SettingsControls';

const VALUE = 'text-sm text-[var(--halo-text-secondary)]';
const megabytes = (bytes?: number) => (bytes === undefined ? 'Unknown' : `${(bytes / (1024 * 1024)).toFixed(1)} MB`);

export function StoragePage() {
  const { session, preferences, updatePreferences } = useAuthStore();
  const userId = session?.userId ?? '';
  const [indexed, setIndexed] = useState<number | null>(null);
  const [usage, setUsage] = useState<{ usage?: number } | null>(null);
  const [notice, setNotice] = useState<Notice | null>(null);

  useEffect(() => {
    if (!userId) return;
    let active = true;
    HaloStorage.countSearchEntries(userId).then(
      (count) => active && setIndexed(count),
      () => {},
    );
    // Not every browser says, or wants to say.
    (navigator.storage?.estimate?.() ?? Promise.resolve({})).then(
      (estimate: { usage?: number }) => active && setUsage(estimate),
      () => active && setUsage({}),
    );
    return () => {
      active = false;
    };
  }, [userId]);

  async function clear(question: string, work: () => Promise<unknown>, done: string) {
    if (!window.confirm(question)) return;
    setNotice(null);
    try {
      await work();
      setIndexed(await HaloStorage.countSearchEntries(userId));
      setNotice(success(done));
    } catch {
      setNotice({ ok: false, text: 'This browser’s storage couldn’t be cleared.' });
    }
  }

  return (
    <>
      <SettingsGroup title="Message search" note="Halo keeps the messages you’ve seen searchable in this browser only.">
        <SettingsSwitch
          label="Add new messages to search"
          checked={!preferences.searchHistoryPaused}
          onChange={(on) => void updatePreferences({ searchHistoryPaused: !on })}
        />
        <SettingsRow label="Searchable messages">
          <span className={VALUE}>{indexed === null ? '…' : indexed.toLocaleString()}</span>
        </SettingsRow>
        <SettingsAction
          danger
          label="Clear message search"
          onClick={() =>
            void clear(
              'Clear message search? Messages become searchable again as Halo loads them.',
              () => HaloStorage.clearSearchIndex(userId),
              'Message search was cleared.',
            )
          }
        />
      </SettingsGroup>
      <SettingsGroup title="This browser" note="Saved data includes your drafts, reminders, custom effects and chat backgrounds, as well as message search. Your messages stay on the server.">
        <SettingsRow label="Storage used">
          <span className={VALUE}>{usage === null ? '…' : megabytes(usage.usage)}</span>
        </SettingsRow>
        <SettingsAction
          danger
          label="Clear saved data"
          onClick={() =>
            void clear(
              'Clear saved data? Your drafts, reminders, custom effects and chat backgrounds in this browser are deleted for good.',
              async () => {
                await HaloStorage.clearAccountDerivedData(userId);
                // The open chat's background is gone too.
                window.dispatchEvent(new CustomEvent('halo:room-appearance', { detail: {} }));
              },
              'Saved data was cleared.',
            )
          }
        />
      </SettingsGroup>
      <NoticeText notice={notice} />
    </>
  );
}
