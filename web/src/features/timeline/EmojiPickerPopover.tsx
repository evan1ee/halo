import { useMemo, useState } from 'react';
import { Input } from '@/components/ui/input';

const EMOJI_CATEGORIES: Array<{ label: string; items: Array<[string, string]> }> = [
  {
    label: 'Smileys',
    items: [
      ['😀', 'grinning smile happy'], ['😂', 'joy laugh tears'], ['🤣', 'rofl laugh'], ['😊', 'blush smile'],
      ['😍', 'heart eyes love'], ['🥰', 'hearts love'], ['😘', 'kiss'], ['😎', 'cool sunglasses'],
      ['🤔', 'thinking'], ['😅', 'sweat nervous'], ['😢', 'cry sad'], ['😭', 'sob cry'],
      ['😡', 'angry rage'], ['🤯', 'mind blown'], ['🥳', 'party celebrate'], ['🤩', 'star struck'],
      ['😴', 'sleep tired'], ['🤗', 'hug'], ['🤭', 'giggle'], ['🫡', 'salute'],
      ['🙃', 'upside down'], ['😉', 'wink'], ['😬', 'grimace'], ['🥹', 'touched'],
    ],
  },
  {
    label: 'Hands & Heart',
    items: [
      ['👍', 'thumbs up ok yes'], ['👎', 'thumbs down no'], ['👏', 'clap applause'], ['🙌', 'raised hands'],
      ['🙏', 'pray thanks please'], ['🤝', 'handshake deal'], ['✌️', 'peace victory'], ['🤞', 'fingers crossed'],
      ['💪', 'muscle strong'], ['👋', 'wave hello'], ['🫶', 'heart hands'], ['❤️', 'red heart love'],
      ['🧡', 'orange heart'], ['💛', 'yellow heart'], ['💚', 'green heart'], ['💙', 'blue heart'],
      ['💜', 'purple heart'], ['🔥', 'fire lit'], ['✨', 'sparkles magic'], ['🎉', 'party confetti'],
    ],
  },
  {
    label: 'Food & Drink',
    items: [
      ['☕', 'coffee'], ['🍵', 'tea'], ['🍺', 'beer'], ['🥂', 'cheers champagne'],
      ['🍕', 'pizza'], ['🍔', 'burger'], ['🍜', 'ramen noodles'], ['🍣', 'sushi'],
      ['🌮', 'taco'], ['🍰', 'cake'], ['🍦', 'ice cream'], ['🥐', 'croissant breakfast'],
      ['🍎', 'apple'], ['🍓', 'strawberry'], ['🥑', 'avocado'], ['🍿', 'popcorn movie'],
    ],
  },
  {
    label: 'Activities & Objects',
    items: [
      ['🎯', 'target goal'], ['🏆', 'trophy winner'], ['🎮', 'game controller'], ['🎬', 'movie film'],
      ['🎵', 'music note'], ['🎸', 'guitar'], ['📷', 'camera photo'], ['💻', 'laptop work'],
      ['📱', 'phone'], ['📚', 'books study'], ['💡', 'lightbulb idea'], ['🚀', 'rocket launch'],
      ['✈️', 'airplane travel'], ['🚗', 'car road trip'], ['🏠', 'home'], ['🎁', 'gift card'],
      ['📅', 'calendar'], ['⏰', 'alarm clock'], ['🔒', 'lock secure'], ['✅', 'check done'],
    ],
  },
];

interface EmojiPickerPopoverProps {
  onSelect: (emoji: string) => void;
  onClose?: () => void;
}

export function EmojiPickerPopover({ onSelect, onClose }: EmojiPickerPopoverProps) {
  const [query, setQuery] = useState('');

  const filtered = useMemo(() => {
    const q = query.trim().toLowerCase();
    if (!q) return EMOJI_CATEGORIES;
    return EMOJI_CATEGORIES.map((cat) => ({
      ...cat,
      items: cat.items.filter(([emoji, kw]) => emoji.includes(q) || kw.includes(q)),
    })).filter((cat) => cat.items.length > 0);
  }, [query]);

  return (
    <div className="w-72 rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-elevated)] p-2.5 shadow-xl space-y-2">
      <Input
        value={query}
        onChange={(e) => setQuery(e.target.value)}
        placeholder="Search emoji…"
        aria-label="Search emoji"
        className="h-8 text-xs"
      />
      <div className="max-h-56 overflow-y-auto space-y-2 pr-1">
        {filtered.length === 0 ? (
          <p className="py-4 text-center text-xs text-[var(--halo-text-secondary)]">No matching emoji.</p>
        ) : (
          filtered.map((cat) => (
            <div key={cat.label} className="space-y-1">
              <div className="text-[10px] font-semibold uppercase tracking-wider text-[var(--halo-text-secondary)]">
                {cat.label}
              </div>
              <div className="grid grid-cols-8 gap-0.5">
                {cat.items.map(([emoji, kw]) => (
                  <button
                    key={emoji}
                    type="button"
                    title={kw}
                    onClick={() => {
                      onSelect(emoji);
                      onClose?.();
                    }}
                    className="h-8 w-8 rounded hover:bg-[var(--halo-secondary-bg)] text-lg flex items-center justify-center cursor-pointer"
                  >
                    {emoji}
                  </button>
                ))}
              </div>
            </div>
          ))
        )}
      </div>
    </div>
  );
}
