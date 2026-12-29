/**
 * The safe subset of a message's `formatted_body`, as plain data. The HTML comes from other people, so it never reaches the page:
 * it is read into an inert document (which runs no script and loads nothing), and only what this file names comes out of it.
 * The subset is the one iOS shows (`RichTextParser`): the same tags, link schemes and table limits. Other tags leave their text.
 */
export type RichNode =
  | string
  | { kind: 'lineBreak' | 'divider' }
  | { kind: 'bold' | 'italic' | 'strike' | 'underline' | 'code' | 'paragraph' | 'quote'; children: RichNode[] }
  | { kind: 'link'; href: string; children: RichNode[] }
  | { kind: 'spoiler'; reason?: string; children: RichNode[] }
  | { kind: 'heading'; level: number; children: RichNode[] }
  | { kind: 'codeBlock'; language?: string; code: string }
  | { kind: 'list'; start?: number; items: RichNode[][] }
  | { kind: 'table'; rows: RichTableRow[]; truncated: boolean }
  | { kind: 'emoticon'; mxcUrl: string; alt: string };

export interface RichTableRow {
  cells: { isHeader: boolean; children: RichNode[] }[];
}

export const MATRIX_HTML_FORMAT = 'org.matrix.custom.html';

/** More than a Matrix event can hold. */
const MAX_LENGTH = 65_536;
const MAX_NODES = 5_000;
/** Checked before parsing: the time a browser takes for nested, unclosed tags grows with the square of their number. */
const MAX_TAGS = 5_000;
/** How deep the HTML may go before the message shows as plain text. */
const MAX_DEPTH = 100;
/** How many quotes, lists and tables may sit in each other; deeper ones keep only their content. */
const MAX_NESTING = 6;
const MAX_TABLE_ROWS = 50;
const MAX_TABLE_COLUMNS = 12;

const LINK_SCHEMES = new Set(['http:', 'https:', 'mailto:', 'matrix:']);
/** Gone with everything in them. `mx-reply` quotes the message a reply is to, which shows on its own. */
const DROPPED = new Set(['mx-reply', 'script', 'style', 'iframe', 'object', 'embed', 'svg', 'math', 'template']);
const INLINE = new Map<string, 'bold' | 'italic' | 'strike' | 'underline' | 'code'>([
  ['b', 'bold'], ['strong', 'bold'],
  ['i', 'italic'], ['em', 'italic'],
  ['s', 'strike'], ['del', 'strike'], ['strike', 'strike'],
  ['u', 'underline'],
  ['code', 'code'],
]);

/** The address of a link that may be opened, or null. */
export function safeLink(href: string | null): string | null {
  if (!href) return null;
  try {
    // Parsed as the browser will parse it, so the scheme checked here is the scheme it opens.
    const url = new URL(href);
    return LINK_SCHEMES.has(url.protocol) ? url.href : null;
  } catch {
    return null;
  }
}

/** Strict `mxc://<server>/<mediaId>` check for inline MSC2545 emoticons: rejects whitespace and `..` segments. */
export function safeMxcUrl(raw: string | null): string | null {
  if (!raw || !raw.startsWith('mxc://') || /\s/.test(raw)) return null;
  const rest = raw.slice('mxc://'.length);
  const slash = rest.indexOf('/');
  if (slash <= 0 || slash === rest.length - 1) return null;
  const server = rest.slice(0, slash);
  const mediaId = rest.slice(slash + 1);
  if (!server || !mediaId || mediaId.includes('..') || mediaId.includes('/')) return null;
  return raw;
}

/** Thrown for HTML no person writes: too long, too deep or in too many pieces. */
class TooComplex extends Error {}

interface Place {
  depth: number;
  nesting: number;
  inLink: boolean;
}

/** What to show of `html`, or null when that is nothing, or too much: the message's plain text then stands in for it. */
export function parseRichText(html: string): RichNode[] | null {
  if (html.length > MAX_LENGTH || html.split('<').length > MAX_TAGS) return null;
  try {
    const nodes = new Reader().children(new DOMParser().parseFromString(html, 'text/html').body, { depth: 0, nesting: 0, inLink: false });
    return nodes.some(hasContent) ? nodes : null;
  } catch (err) {
    if (err instanceof TooComplex) return null;
    throw err;
  }
}

function hasContent(node: RichNode): boolean {
  if (typeof node === 'string') return node.trim() !== '';
  switch (node.kind) {
    case 'lineBreak':
    case 'divider':
      return false;
    case 'codeBlock':
    case 'emoticon':
      return true;
    case 'list':
      return node.items.some((item) => item.some(hasContent));
    case 'table':
      return node.rows.some(({ cells }) => cells.some(({ children }) => children.some(hasContent)));
    default:
      return node.children.some(hasContent);
  }
}

class Reader {
  private nodes = 0;

  children(parent: Node, place: Place): RichNode[] {
    if (place.depth > MAX_DEPTH) throw new TooComplex();
    const result: RichNode[] = [];
    for (let child = parent.firstChild; child; child = child.nextSibling) {
      this.count();
      if (child.nodeType === Node.TEXT_NODE) result.push(child.nodeValue ?? '');
      else if (isElement(child)) result.push(...this.element(child, { ...place, depth: place.depth + 1 }));
    }
    return result;
  }

  private count(): void {
    this.nodes += 1;
    if (this.nodes > MAX_NODES) throw new TooComplex();
  }

  private element(element: Element, place: Place): RichNode[] {
    const tag = element.localName;
    if (DROPPED.has(tag)) return [];
    const inline = INLINE.get(tag);
    if (inline) return [{ kind: inline, children: this.children(element, place) }];

    const nested = { ...place, nesting: place.nesting + 1 };
    const mayNest = place.nesting < MAX_NESTING;
    switch (tag) {
      case 'br':
        return [{ kind: 'lineBreak' }];
      case 'hr':
        return [{ kind: 'divider' }];
      case 'img': {
        // Never loaded unless explicitly marked as an MSC2545 emoticon with a strict mxc:// URI.
        const text = element.getAttribute('alt') || element.getAttribute('title');
        if (element.hasAttribute('data-mx-emoticon')) {
          const mxcUrl = safeMxcUrl(element.getAttribute('src'));
          if (mxcUrl) return [{ kind: 'emoticon', mxcUrl, alt: text || ':emoji:' }];
        }
        return text ? [text] : [];
      }
      case 'a': {
        const href = place.inLink ? null : safeLink(element.getAttribute('href'));
        const children = this.children(element, { ...place, inLink: place.inLink || href !== null });
        return href ? [{ kind: 'link', href, children }] : children;
      }
      case 'span': {
        const children = this.children(element, place);
        const reason = element.getAttribute('data-mx-spoiler');
        return reason === null ? children : [{ kind: 'spoiler', reason: reason.trim() || undefined, children }];
      }
      case 'h1': case 'h2': case 'h3': case 'h4': case 'h5': case 'h6':
        return [{ kind: 'heading', level: Number(tag[1]), children: this.children(element, place) }];
      case 'pre': {
        const code = this.text(element, place.depth).replace(/\n$/, '');
        return code ? [{ kind: 'codeBlock', language: languageOf(element), code }] : [];
      }
      case 'blockquote':
        return mayNest ? [{ kind: 'quote', children: this.children(element, nested) }] : this.paragraph(element, place);
      case 'ul': case 'ol':
        return mayNest ? this.list(element, nested) : this.paragraph(element, place);
      case 'table':
        return mayNest ? this.table(element as HTMLTableElement, nested) : this.paragraph(element, place);
      case 'p': case 'div': case 'li': case 'tr': case 'caption':
        return this.paragraph(element, place);
      default:
        return this.children(element, place);
    }
  }

  private paragraph(element: Element, place: Place): RichNode[] {
    const children = this.children(element, place);
    return children.some((child) => typeof child !== 'string' || child.trim()) ? [{ kind: 'paragraph', children }] : [];
  }

  private list(element: Element, place: Place): RichNode[] {
    const items: RichNode[][] = [];
    for (let child = element.firstChild; child; child = child.nextSibling) {
      this.count();
      if (!isElement(child)) {
        if (child.nodeType === Node.TEXT_NODE && child.nodeValue?.trim()) items.push([child.nodeValue]);
      } else if (child.localName === 'li') {
        items.push(this.children(child, place));
      } else {
        // A list straight inside a list belongs to the item before it.
        const nodes = this.element(child, place);
        const last = items.at(-1);
        if (last) last.push(...nodes);
        else if (nodes.length > 0) items.push(nodes);
      }
    }
    if (items.length === 0) return [];
    if (element.localName === 'ul') return [{ kind: 'list', items }];
    const start = Number.parseInt(element.getAttribute('start') ?? '1', 10) || 1;
    return [{ kind: 'list', start: Math.max(1, Math.min(start, 9_999)), items }];
  }

  private table(element: HTMLTableElement, place: Place): RichNode[] {
    const all = [...element.rows];
    let truncated = all.length > MAX_TABLE_ROWS;
    const rows = all.slice(0, MAX_TABLE_ROWS).map((row): RichTableRow => {
      this.count();
      truncated ||= row.cells.length > MAX_TABLE_COLUMNS;
      return {
        cells: [...row.cells].slice(0, MAX_TABLE_COLUMNS).map((cell) => ({
          isHeader: cell.localName === 'th',
          children: this.children(cell, { ...place, depth: place.depth + 1 }),
        })),
      };
    });
    const caption = element.caption ? this.paragraph(element.caption, place) : [];
    return rows.length > 0 ? [...caption, { kind: 'table', rows, truncated }] : caption;
  }

  /** The text of a code block, whose own markup (syntax colours of another client) doesn't matter. */
  private text(parent: Node, depth: number): string {
    if (depth > MAX_DEPTH) throw new TooComplex();
    let result = '';
    for (let child = parent.firstChild; child; child = child.nextSibling) {
      this.count();
      if (child.nodeType === Node.TEXT_NODE) result += child.nodeValue ?? '';
      else if (isElement(child) && !DROPPED.has(child.localName)) result += child.localName === 'br' ? '\n' : this.text(child, depth + 1);
    }
    return result;
  }
}

function isElement(node: Node): node is Element {
  return node.nodeType === Node.ELEMENT_NODE;
}

function languageOf(pre: Element): string | undefined {
  for (const element of [pre, pre.querySelector('code')]) {
    const name = [...(element?.classList ?? [])].find((name) => name.startsWith('language-'));
    if (name && name.length > 'language-'.length) return name.slice('language-'.length);
  }
  return undefined;
}
