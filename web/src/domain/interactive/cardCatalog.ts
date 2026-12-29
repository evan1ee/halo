/**
 * Halo Card templates, artwork styles, and collection grouping (matching iOS `CardTemplate.swift`, `CardArtwork.swift`, `CardCollection.swift`).
 */
import type { CardCategory, CardOpName, CardState } from './card';
import { computeCardStatus } from './card';

export type CardArtworkId =
  | 'sunrise'
  | 'aurora'
  | 'midnight'
  | 'rose'
  | 'ocean'
  | 'forest'
  | 'gold'
  | 'confetti'
  | 'nebula'
  | 'paper';

export interface CardArtworkStyle {
  id: CardArtworkId;
  label: string;
  usesDarkText: boolean;
  gradientCss: string;
  frameColor: string;
  scrimCss: string;
}

export const CARD_ARTWORKS: readonly CardArtworkStyle[] = [
  {
    id: 'sunrise',
    label: 'Sunrise',
    usesDarkText: false,
    gradientCss: 'linear-gradient(135deg, #C9464E 0%, #A42E5C 50%, #4B226E 100%)',
    frameColor: 'rgba(255, 214, 178, 0.42)',
    scrimCss: 'linear-gradient(180deg, rgba(58,14,32,0.16) 0%, rgba(58,14,32,0.44) 100%)',
  },
  {
    id: 'aurora',
    label: 'Aurora',
    usesDarkText: false,
    gradientCss: 'linear-gradient(135deg, #0A3854 0%, #1F8070 50%, #6F3EB8 100%)',
    frameColor: 'rgba(184, 240, 230, 0.36)',
    scrimCss: 'linear-gradient(180deg, rgba(7,28,46,0.12) 0%, rgba(7,28,46,0.36) 100%)',
  },
  {
    id: 'midnight',
    label: 'Midnight',
    usesDarkText: false,
    gradientCss: 'linear-gradient(135deg, #0B1034 0%, #20287D 50%, #2C2470 100%)',
    frameColor: 'rgba(186, 204, 255, 0.38)',
    scrimCss: 'linear-gradient(180deg, rgba(5,8,28,0.08) 0%, rgba(5,8,28,0.32) 100%)',
  },
  {
    id: 'rose',
    label: 'Rose',
    usesDarkText: false,
    gradientCss: 'linear-gradient(135deg, #B83A65 0%, #9C2858 50%, #57143C 100%)',
    frameColor: 'rgba(255, 204, 224, 0.40)',
    scrimCss: 'linear-gradient(180deg, rgba(56,12,34,0.14) 0%, rgba(56,12,34,0.42) 100%)',
  },
  {
    id: 'ocean',
    label: 'Ocean',
    usesDarkText: false,
    gradientCss: 'linear-gradient(135deg, #1970A8 0%, #145B9E 50%, #0E2866 100%)',
    frameColor: 'rgba(188, 232, 255, 0.38)',
    scrimCss: 'linear-gradient(180deg, rgba(7,30,56,0.12) 0%, rgba(7,30,56,0.38) 100%)',
  },
  {
    id: 'forest',
    label: 'Forest',
    usesDarkText: false,
    gradientCss: 'linear-gradient(135deg, #2B7849 0%, #1E663D 50%, #093328 100%)',
    frameColor: 'rgba(188, 236, 204, 0.38)',
    scrimCss: 'linear-gradient(180deg, rgba(6,30,22,0.12) 0%, rgba(6,30,22,0.38) 100%)',
  },
  {
    id: 'gold',
    label: 'Gold',
    usesDarkText: false,
    gradientCss: 'linear-gradient(135deg, #AD7517 0%, #945F10 50%, #563507 100%)',
    frameColor: 'rgba(255, 232, 163, 0.48)',
    scrimCss: 'linear-gradient(180deg, rgba(46,28,4,0.24) 0%, rgba(46,28,4,0.48) 100%)',
  },
  {
    id: 'confetti',
    label: 'Confetti',
    usesDarkText: false,
    gradientCss: 'linear-gradient(135deg, #B8356E 0%, #7A32A8 50%, #1C7D68 100%)',
    frameColor: 'rgba(255, 224, 240, 0.38)',
    scrimCss: 'linear-gradient(180deg, rgba(36,16,46,0.18) 0%, rgba(36,16,46,0.44) 100%)',
  },
  {
    id: 'nebula',
    label: 'Nebula',
    usesDarkText: false,
    gradientCss: 'linear-gradient(135deg, #361870 0%, #4D2287 50%, #5A2385 100%)',
    frameColor: 'rgba(224, 196, 255, 0.38)',
    scrimCss: 'linear-gradient(180deg, rgba(18,8,41,0.10) 0%, rgba(18,8,41,0.36) 100%)',
  },
  {
    id: 'paper',
    label: 'Paper',
    usesDarkText: true,
    gradientCss: 'linear-gradient(135deg, #FAF4E6 0%, #EFE3C8 50%, #D9C69D 100%)',
    frameColor: 'rgba(110, 85, 53, 0.34)',
    scrimCss: 'none',
  },
];

const ARTWORK_BY_ID = new Map<string, CardArtworkStyle>(CARD_ARTWORKS.map((a) => [a.id, a]));

const CATEGORY_DEFAULT_ARTWORK: Record<CardCategory, CardArtworkId> = {
  experience: 'sunrise',
  gift: 'rose',
  service: 'ocean',
  time: 'midnight',
  privilege: 'gold',
  challenge: 'forest',
  mystery: 'nebula',
  friendship: 'confetti',
};

export function resolveCardArtwork(artTemplate: string | undefined, category: CardCategory): CardArtworkStyle {
  if (artTemplate && ARTWORK_BY_ID.has(artTemplate)) return ARTWORK_BY_ID.get(artTemplate)!;
  return ARTWORK_BY_ID.get(CATEGORY_DEFAULT_ARTWORK[category])!;
}

export interface CardTemplate {
  id: string;
  title: string;
  description: string;
  category: CardCategory;
  artwork: CardArtworkId;
  emoji: string;
}

export const CARD_TEMPLATES: readonly CardTemplate[] = [
  { id: 'custom', title: 'Custom card', description: '', category: 'gift', artwork: 'rose', emoji: '🎁' },
  {
    id: 'breakfast_in_bed',
    title: 'Breakfast in bed',
    description: "I'll bring you breakfast in bed, just the way you like it.",
    category: 'service',
    artwork: 'sunrise',
    emoji: '🥐',
  },
  {
    id: 'movie_night',
    title: 'Movie night',
    description: 'You pick the film, I bring the snacks and the blanket.',
    category: 'experience',
    artwork: 'midnight',
    emoji: '🎬',
  },
  {
    id: 'massage',
    title: 'A massage',
    description: 'Thirty minutes of shoulders, back and no complaints.',
    category: 'service',
    artwork: 'aurora',
    emoji: '💆',
  },
  {
    id: 'day_off_chores',
    title: 'Day off chores',
    description: "One whole day without a single chore. I've got them all.",
    category: 'privilege',
    artwork: 'gold',
    emoji: '🧹',
  },
  {
    id: 'coffee_on_me',
    title: 'Coffee on me',
    description: 'Your next coffee is on me, wherever and whenever.',
    category: 'gift',
    artwork: 'paper',
    emoji: '☕',
  },
  {
    id: 'adventure_day',
    title: 'Adventure day',
    description: 'A day out somewhere new. Wear comfortable shoes.',
    category: 'challenge',
    artwork: 'forest',
    emoji: '🧭',
  },
  {
    id: 'mystery_surprise',
    title: 'Mystery surprise',
    description: "I'll plan something. You won't know what until it happens.",
    category: 'mystery',
    artwork: 'nebula',
    emoji: '🎁',
  },
  {
    id: 'best_friend_pass',
    title: 'Best-friend pass',
    description: "One favour, no questions asked. I've got your back.",
    category: 'friendship',
    artwork: 'confetti',
    emoji: '🫶',
  },
  {
    id: 'skip_the_dishes',
    title: 'Skip the dishes',
    description: 'Good for one night off washing up.',
    category: 'privilege',
    artwork: 'ocean',
    emoji: '🍽️',
  },
  {
    id: 'choose_the_restaurant',
    title: 'Choose the restaurant',
    description: 'You decide where we eat. No vetoes.',
    category: 'privilege',
    artwork: 'sunrise',
    emoji: '🍜',
  },
  {
    id: 'road_trip',
    title: 'Road trip',
    description: 'A weekend drive, a playlist you choose and a destination we find on the way.',
    category: 'experience',
    artwork: 'aurora',
    emoji: '🚗',
  },
  {
    id: 'thirty_minutes',
    title: 'Thirty minutes of my time',
    description: 'Thirty minutes of my full attention, for anything you like.',
    category: 'time',
    artwork: 'midnight',
    emoji: '⏳',
  },
];

export type CardCollectionGroup =
  | 'waitingForMe'
  | 'ready'
  | 'waitingForOther'
  | 'used'
  | 'expired'
  | 'closed';

export const CARD_GROUP_LABELS: Record<CardCollectionGroup, string> = {
  waitingForMe: 'Waiting for you',
  ready: 'Ready to redeem',
  waitingForOther: 'Waiting for reply',
  used: 'Completed',
  expired: 'Expired',
  closed: 'Closed',
};

export function allowedCardOps(
  card: Pick<CardState, 'phase' | 'expiresAt' | 'issuer' | 'recipient'>,
  me: string,
  nowMs: number,
): CardOpName[] {
  const status = computeCardStatus(card, nowMs);
  if (status === 'issued' && me === card.recipient) return ['accept', 'reject'];
  if (status === 'issued' && me === card.issuer) return ['cancel'];
  if (status === 'accepted' && me === card.recipient) return ['redeem'];
  if (status === 'redeemed' && me === card.issuer) return ['fulfill'];
  if (status === 'fulfilled' && me === card.recipient) return ['confirm', 'dispute'];
  return [];
}

export function cardCollectionGroup(
  card: Pick<CardState, 'phase' | 'expiresAt' | 'issuer' | 'recipient'>,
  me: string,
  nowMs: number,
): CardCollectionGroup {
  const ops = allowedCardOps(card, me, nowMs);
  if (ops.some((op) => op !== 'cancel' && op !== 'redeem')) return 'waitingForMe';
  const status = computeCardStatus(card, nowMs);
  switch (status) {
    case 'accepted':
      return 'ready';
    case 'issued':
    case 'redeemed':
    case 'fulfilled':
      return 'waitingForOther';
    case 'completed':
      return 'used';
    case 'expired':
      return 'expired';
    case 'rejected':
    case 'cancelled':
      return 'closed';
  }
}

export function countWaitingCards(
  cards: ReadonlyArray<Pick<CardState, 'phase' | 'expiresAt' | 'issuer' | 'recipient'>>,
  me: string,
  nowMs: number,
): number {
  let count = 0;
  for (const c of cards) {
    if (cardCollectionGroup(c, me, nowMs) === 'waitingForMe') count += 1;
  }
  return count;
}
