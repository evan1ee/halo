import { MATRIX_HTML_FORMAT, parseRichText, safeLink, type RichNode } from './richText';

export interface OutgoingMessageContent {
  msgtype: 'm.text' | 'm.emote';
  body: string;
  formattedBody?: string;
  mentions: string[];
}

const FENCED_CODE_RE = /```([A-Za-z0-9_+-]*)\n([\s\S]*?)```/g;
const INLINE_CODE_RE = /`([^`\n]+)`/g;
const MENTION_RE = /(?<![A-Za-z0-9._=/-])(@[A-Za-z0-9._=+/-]+:[A-Za-z0-9.-]+(?::\d{1,5})?)/g;
const LINK_RE = /\[([^\]\n]+)\]\(([^)\s]+)\)/g;
const SPOILER_RE = /\|\|([^|\n][^|\n]*?)\|([^|\n]+?)\|\||\|\|([^|\n]+?)\|\|/g;
const BOLD_RE = /\*\*([^\n*]+(?:\*(?!\*)[^\n*]*)*)\*\*/g;
const STRIKE_RE = /~~([^\n~]+)~~/g;
const ITALIC_RE = /(?<!\*)\*([^\n*]+)\*(?!\*)/g;

export function escapeHtml(text: string): string {
  return text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');
}

function escapeAttr(text: string): string {
  return escapeHtml(text).replaceAll("'", '&#39;');
}

interface PlaceholderToken {
  plain: string;
  html: string;
}

/**
 * Formats user-typed composer text into Matrix `m.room.message` content:
 * supports `/me <action>` emotes, fenced & inline code, spoilers (`||secret||` and `||reason|secret||`),
 * bold/italic/strikethrough, safe Markdown links, and `@user:server` mentions.
 * Leaves `formattedBody` undefined when no formatting, spoiler, or mention was used.
 */
export function formatOutgoingMessage(
  raw: string,
  options?: { emoticons?: ReadonlyMap<string, string> },
): OutgoingMessageContent {
  let msgtype: 'm.text' | 'm.emote' = 'm.text';
  let source = raw;
  const emoteMatch = /^\/me\s+([\s\S]+)$/.exec(raw);
  if (emoteMatch && emoteMatch[1]!.trim().length > 0) {
    msgtype = 'm.emote';
    source = emoteMatch[1]!;
  }

  const tokens: PlaceholderToken[] = [];
  const mentions = new Set<string>();
  let formatted = false;

  const stash = (plain: string, html: string): string => {
    const id = `\uE000H${tokens.length}\uE001`;
    tokens.push({ plain, html });
    return id;
  };

  // 1. Fenced code blocks first so inner syntax & @mentions are untouched.
  let working = source.replace(FENCED_CODE_RE, (_match, lang: string, code: string) => {
    formatted = true;
    const trimmedCode = code.replace(/\n$/, '');
    const cls = lang ? ` class="language-${escapeAttr(lang)}"` : '';
    return stash(
      `\`\`\`${lang}\n${trimmedCode}\n\`\`\``,
      `<pre><code${cls}>${escapeHtml(trimmedCode)}</code></pre>`,
    );
  });

  // 2. Inline code spans.
  working = working.replace(INLINE_CODE_RE, (_match, code: string) => {
    formatted = true;
    return stash(`\`${code}\``, `<code>${escapeHtml(code)}</code>`);
  });

  // 3. Spoilers (`||reason|secret||` or `||secret||`).
  working = working.replace(SPOILER_RE, (_match, reason?: string, reasonedSecret?: string, plainSecret?: string) => {
    formatted = true;
    const trimmedReason = reason?.trim();
    const secret = reasonedSecret ?? plainSecret ?? '';
    if (trimmedReason) {
      return stash(
        `[Spoiler: ${trimmedReason}]`,
        `<span data-mx-spoiler="${escapeAttr(trimmedReason)}">${escapeHtml(secret)}</span>`,
      );
    }
    return stash('[Spoiler]', `<span data-mx-spoiler>${escapeHtml(secret)}</span>`);
  });

  // 4. Safe Markdown links.
  working = working.replace(LINK_RE, (full, label: string, url: string) => {
    const href = safeLink(url);
    if (!href) return full;
    formatted = true;
    return stash(`${label} (${href})`, `<a href="${escapeAttr(href)}">${escapeHtml(label)}</a>`);
  });

  // 5. Escape remaining plain text before applying inline emphasis and mentions.
  const escapeAndReplace = (text: string): string => {
    const escaped = escapeHtml(text);
    const withMentions = escaped.replace(MENTION_RE, (userId: string) => {
      formatted = true;
      mentions.add(userId);
      const href = `https://matrix.to/#/${encodeURIComponent(userId)}`;
      return `<a href="${escapeAttr(href)}">${userId}</a>`;
    });
    const withBold = withMentions.replace(BOLD_RE, (_m, inner: string) => {
      formatted = true;
      return `<strong>${inner}</strong>`;
    });
    const withStrike = withBold.replace(STRIKE_RE, (_m, inner: string) => {
      formatted = true;
      return `<del>${inner}</del>`;
    });
    const withItalic = withStrike.replace(ITALIC_RE, (_m, inner: string) => {
      formatted = true;
      return `<em>${inner}</em>`;
    });
    const emoticons = options?.emoticons;
    if (!emoticons || emoticons.size === 0) return withItalic;
    return withItalic.replace(/:([A-Za-z0-9_+-]{1,64}):/g, (full, code: string) => {
      const mxcUrl = emoticons.get(code);
      if (!mxcUrl || !mxcUrl.startsWith('mxc://')) return full;
      formatted = true;
      return `<img data-mx-emoticon src="${escapeAttr(mxcUrl)}" alt=":${escapeAttr(code)}:" title=":${escapeAttr(code)}:" height="24" />`;
    });
  };

  // Restore tokens into plain body and HTML body separately.
  const parts = working.split(/(\uE000H\d+\uE001)/g);
  const plainParts: string[] = [];
  const htmlParts: string[] = [];

  for (const part of parts) {
    const tokenMatch = /^\uE000H(\d+)\uE001$/.exec(part);
    const token = tokenMatch ? tokens[Number(tokenMatch[1])] : undefined;
    if (token) {
      plainParts.push(token.plain);
      htmlParts.push(token.html);
    } else {
      plainParts.push(stripInlineMarkdown(part));
      htmlParts.push(escapeAndReplace(part).replaceAll('\n', '<br />'));
    }
  }

  const plainBody = plainParts.join('');
  if (!formatted) {
    return { msgtype, body: source, mentions: [] };
  }
  return {
    msgtype,
    body: plainBody,
    formattedBody: htmlParts.join(''),
    mentions: [...mentions],
  };
}

function stripInlineMarkdown(text: string): string {
  return text
    .replace(BOLD_RE, '$1')
    .replace(STRIKE_RE, '$1')
    .replace(ITALIC_RE, '$1');
}

export function buildFormattedMessageFields(formatted: OutgoingMessageContent): Record<string, unknown> {
  const fields: Record<string, unknown> = {
    msgtype: formatted.msgtype,
    body: formatted.body,
  };
  if (formatted.formattedBody !== undefined) {
    fields.format = MATRIX_HTML_FORMAT;
    fields.formatted_body = formatted.formattedBody;
  }
  if (formatted.mentions.length > 0) {
    fields['m.mentions'] = { user_ids: formatted.mentions };
  }
  return fields;
}

/**
 * Reconstructs editable Markdown from a message's `formatted_body` so editing a formatted
 * message preserves bold, italic, strikethrough, code, spoilers, links, quotes, lists, and headings.
 */
export function richHtmlToMarkdown(html: string, fallbackBody: string): string {
  const nodes = parseRichText(html);
  if (!nodes) return fallbackBody;
  const rendered = nodesToMarkdown(nodes).trim();
  return rendered || fallbackBody;
}

function nodesToMarkdown(nodes: RichNode[]): string {
  return nodes.map(nodeToMarkdown).join('');
}

function nodeToMarkdown(node: RichNode): string {
  if (typeof node === 'string') return node;
  switch (node.kind) {
    case 'lineBreak':
      return '\n';
    case 'divider':
      return '\n---\n';
    case 'bold':
      return `**${nodesToMarkdown(node.children)}**`;
    case 'italic':
      return `*${nodesToMarkdown(node.children)}*`;
    case 'strike':
      return `~~${nodesToMarkdown(node.children)}~~`;
    case 'underline':
      return nodesToMarkdown(node.children);
    case 'code':
      return `\`${nodesToMarkdown(node.children)}\``;
    case 'codeBlock':
      return `\`\`\`${node.language ?? ''}\n${node.code}\n\`\`\``;
    case 'spoiler': {
      const inner = nodesToMarkdown(node.children);
      return node.reason ? `||${node.reason}|${inner}||` : `||${inner}||`;
    }
    case 'link': {
      const label = nodesToMarkdown(node.children);
      const matrixToPrefix = 'https://matrix.to/#/';
      if (node.href.startsWith(matrixToPrefix)) {
        const target = decodeURIComponent(node.href.slice(matrixToPrefix.length));
        if (target === label) return label;
      }
      return `[${label}](${node.href})`;
    }
    case 'heading':
      return `${'#'.repeat(node.level)} ${nodesToMarkdown(node.children)}\n`;
    case 'paragraph':
      return `${nodesToMarkdown(node.children)}\n`;
    case 'quote':
      return nodesToMarkdown(node.children)
        .split('\n')
        .map((line) => (line ? `> ${line}` : '>'))
        .join('\n');
    case 'list':
      return node.items
        .map((item, idx) => {
          const prefix = node.start !== undefined ? `${node.start + idx}. ` : '- ';
          return `${prefix}${nodesToMarkdown(item).trim()}`;
        })
        .join('\n');
    case 'table':
      return node.rows
        .map((row) => row.cells.map((cell) => nodesToMarkdown(cell.children).trim()).join(' | '))
        .join('\n');
    case 'emoticon':
      return node.alt;
  }
}
