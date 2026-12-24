const graphemes = new Intl.Segmenter('en', { granularity: 'grapheme' });

/** Length as iOS counts it: what a person sees as one character is one, however many code units it takes. */
function characterCount(text: string): number {
  let count = 0;
  for (const _segment of graphemes.segment(text)) count += 1;
  return count;
}

export function hasAtMost(text: string, characters: number): boolean {
  // A character takes at least one code unit, so most texts need no counting.
  return text.length <= characters || characterCount(text) <= characters;
}

/** Text a person can read: not only spaces, and within the limit. It is kept as written, as every other client keeps it. */
export function isReadableText(value: unknown, characters: number): value is string {
  return typeof value === 'string' && value.trim().length > 0 && hasAtMost(value, characters);
}

/** A field that may be left out. A value of another type is an error, not a missing field. */
export function isOptionalText(value: unknown, characters: number): value is string | null | undefined {
  return value === undefined || value === null || (typeof value === 'string' && hasAtMost(value, characters));
}
