import { describe, expect, it } from 'vitest';
import { buildFormattedMessageFields, formatOutgoingMessage, richHtmlToMarkdown } from '../outgoingRichText';

describe('formatOutgoingMessage', () => {
  it('leaves plain text unformatted', () => {
    const out = formatOutgoingMessage('Hello world');
    expect(out).toEqual({ msgtype: 'm.text', body: 'Hello world', mentions: [] });
    expect(buildFormattedMessageFields(out)).toEqual({ msgtype: 'm.text', body: 'Hello world' });
  });

  it('formats /me emotes with optional Markdown', () => {
    expect(formatOutgoingMessage('/me waves')).toEqual({
      msgtype: 'm.emote',
      body: 'waves',
      mentions: [],
    });
    const rich = formatOutgoingMessage('/me waves **enthusiastically**');
    expect(rich.msgtype).toBe('m.emote');
    expect(rich.body).toBe('waves enthusiastically');
    expect(rich.formattedBody).toBe('waves <strong>enthusiastically</strong>');
  });

  it('formats spoilers with and without reasons using Matrix fallbacks', () => {
    const plain = formatOutgoingMessage('Ending: ||he lives||');
    expect(plain.body).toBe('Ending: [Spoiler]');
    expect(plain.formattedBody).toBe('Ending: <span data-mx-spoiler>he lives</span>');

    const reasoned = formatOutgoingMessage('||movie|the twist||');
    expect(reasoned.body).toBe('[Spoiler: movie]');
    expect(reasoned.formattedBody).toBe('<span data-mx-spoiler="movie">the twist</span>');
  });

  it('escapes HTML and rejects unsafe link schemes', () => {
    const escaped = formatOutgoingMessage('<script>alert(1)</script> **bold**');
    expect(escaped.formattedBody).toBe('&lt;script&gt;alert(1)&lt;/script&gt; <strong>bold</strong>');

    const unsafe = formatOutgoingMessage('[click](javascript:alert(1))');
    expect(unsafe.formattedBody).toBeUndefined();
    expect(unsafe.body).toBe('[click](javascript:alert(1))');
  });

  it('formats mentions outside code spans and deduplicates them', () => {
    const out = formatOutgoingMessage('Hi @alice:halo.test and @alice:halo.test, not `@bob:halo.test`');
    expect(out.mentions).toEqual(['@alice:halo.test']);
    expect(out.formattedBody).toContain('href="https://matrix.to/#/%40alice%3Ahalo.test"');
    expect(out.formattedBody).toContain('<code>@bob:halo.test</code>');
    expect(buildFormattedMessageFields(out)['m.mentions']).toEqual({ user_ids: ['@alice:halo.test'] });
  });

  it('formats inline markdown, safe links, and fenced code blocks', () => {
    const out = formatOutgoingMessage('**b** *i* ~~s~~ [docs](https://matrix.org)\n```ts\nconst x = 1 < 2;\n```');
    expect(out.formattedBody).toContain('<strong>b</strong>');
    expect(out.formattedBody).toContain('<em>i</em>');
    expect(out.formattedBody).toContain('<del>s</del>');
    expect(out.formattedBody).toContain('<a href="https://matrix.org/">docs</a>');
    expect(out.formattedBody).toContain('<pre><code class="language-ts">const x = 1 &lt; 2;</code></pre>');
  });
});

describe('richHtmlToMarkdown', () => {
  it('reconstructs editable Markdown for common formatting and spoilers', () => {
    const html = '<strong>Bold</strong> <em>italic</em> <del>old</del> <code>x</code> <span data-mx-spoiler="hint">secret</span> <a href="https://matrix.org">Matrix</a>';
    expect(richHtmlToMarkdown(html, 'fallback')).toBe(
      '**Bold** *italic* ~~old~~ `x` ||hint|secret|| [Matrix](https://matrix.org/)',
    );
  });

  it('preserves bare Matrix mentions without wrapping them as links', () => {
    const html = 'Hey <a href="https://matrix.to/#/%40alice%3Ahalo.test">@alice:halo.test</a>';
    expect(richHtmlToMarkdown(html, 'Hey @alice:halo.test')).toBe('Hey @alice:halo.test');
  });

  it('falls back to plain body when HTML is empty or unparseable', () => {
    expect(richHtmlToMarkdown('<script>bad()</script>', 'fallback')).toBe('fallback');
  });
});
