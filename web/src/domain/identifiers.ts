const MAX_IDENTIFIER_BYTES = 255;

/** The checks of HaloFoundation's `MatrixIdentifier`: both clients must accept the same people and events. */
function isIdentifier(value: unknown, sigil: string): value is string {
  return (
    typeof value === 'string' &&
    value.length > 1 &&
    value.startsWith(sigil) &&
    !/\s/.test(value) &&
    new TextEncoder().encode(value).length <= MAX_IDENTIFIER_BYTES
  );
}

export function isValidMatrixUserId(value: unknown): value is string {
  if (!isIdentifier(value, '@')) return false;
  const colon = value.indexOf(':');
  return colon > 1 && colon < value.length - 1;
}

export function isValidMatrixEventId(value: unknown): value is string {
  return isIdentifier(value, '$');
}
