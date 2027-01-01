import { useAuthStore } from '@/stores/authStore';
import { SettingsGroup, SettingsSwitch } from './SettingsControls';

export function ChatsPage() {
  const { preferences, updatePreferences } = useAuthStore();
  return (
    <>
      <SettingsGroup title="Writing" note={preferences.sendOnEnter ? 'Shift and Return starts a new line.' : 'Return starts a new line.'}>
        <SettingsSwitch label="Send with Return" checked={preferences.sendOnEnter} onChange={(sendOnEnter) => void updatePreferences({ sendOnEnter })} />
      </SettingsGroup>
      <SettingsGroup title="Effects">
        <SettingsSwitch label="Play effect sounds" checked={preferences.effectSound} onChange={(effectSound) => void updatePreferences({ effectSound })} />
      </SettingsGroup>
    </>
  );
}
