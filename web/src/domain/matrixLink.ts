/**
 * Matrix permalink (`https://matrix.to/#/...`) & MSC2312 (`matrix:...`) URI parser
 * (matching iOS `MatrixLink.swift`).
 */

export type MatrixLinkTarget =
  | { kind: 'user'; userId: string }
  | { kind: 'room'; roomIdOrAlias: string; eventId?: string; via: string[] };

function safeDecode(value: string): string {
  try {
    return decodeURIComponent(value);
  } catch {
    return value;
  }
}

export function parseMatrixLink(href: string): MatrixLinkTarget | null {
  const trimmed = href.trim();
  if (!trimmed) return null;

  // https://matrix.to/#/@user:server or https://matrix.to/#/!room:server/$event?via=s1
  if (/^https?:\/\/matrix\.to\/#\//i.test(trimmed)) {
    const fragment = trimmed.split('#/')[1] ?? '';
    const [pathPart = '', queryPart = ''] = fragment.split('?');
    const params = new URLSearchParams(queryPart);
    const via = params.getAll('via');
    const segments = pathPart.split('/').filter(Boolean).map(safeDecode);
    const first = segments[0];
    if (!first) return null;
    if (first.startsWith('@') && first.includes(':')) {
      return { kind: 'user', userId: first };
    }
    if ((first.startsWith('!') || first.startsWith('#')) && first.includes(':')) {
      const eventId = segments[1]?.startsWith('$') ? segments[1] : undefined;
      return { kind: 'room', roomIdOrAlias: first, eventId, via };
    }
    return null;
  }

  // matrix:u/user:server | matrix:r/alias:server[/e/event] | matrix:roomid/id:server[/e/event]
  if (/^matrix:/i.test(trimmed)) {
    const rest = trimmed.slice('matrix:'.length).replace(/^\/+/, '');
    const [pathPart = '', queryPart = ''] = rest.split('?');
    const params = new URLSearchParams(queryPart);
    const via = params.getAll('via');
    const segments = pathPart.split('/').filter(Boolean).map(safeDecode);
    const type = segments[0];
    const id = segments[1];
    if (!type || !id) return null;
    if (type === 'u') {
      return { kind: 'user', userId: id.startsWith('@') ? id : `@${id}` };
    }
    if (type === 'r' || type === 'roomid') {
      const prefix = type === 'r' ? '#' : '!';
      const roomIdOrAlias = id.startsWith(prefix) ? id : `${prefix}${id}`;
      const eventId = segments[2] === 'e' && segments[3] ? (segments[3].startsWith('$') ? segments[3] : `$${segments[3]}`) : undefined;
      return { kind: 'room', roomIdOrAlias, eventId, via };
    }
  }

  return null;
}

export function buildMatrixToUrl(id: string, eventId?: string): string {
  const base = `https://matrix.to/#/${encodeURIComponent(id)}`;
  return eventId ? `${base}/${encodeURIComponent(eventId)}` : base;
}
