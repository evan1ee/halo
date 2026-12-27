import { describe, expect, it, vi } from 'vitest';
import { parseRichText, safeLink, type RichNode } from '../richText';

/** All text that would show. */
function textOf(nodes: RichNode[] | null): string {
  return (nodes ?? []).map((node): string => {
    if (typeof node === 'string') return node;
    if (node.kind === 'codeBlock') return node.code;
    if (node.kind === 'list') return node.items.map(textOf).join('|');
    if (node.kind === 'table') return node.rows.flatMap(({ cells }) => cells.map(({ children }) => textOf(children))).join('|');
    return 'children' in node ? textOf(node.children) : '';
  }).join('');
}

function kinds(nodes: RichNode[] | null): string[] {
  return (nodes ?? []).flatMap((node) => {
    if (typeof node === 'string') return [];
    const inner = node.kind === 'list' ? node.items.flat() : 'children' in node ? node.children : [];
    return [node.kind, ...kinds(inner)];
  });
}

describe('parseRichText', () => {
  it('reads inline styles, and keeps the text of tags it does not know', () => {
    expect(parseRichText('a <strong>b <em>c</em></strong> <blink>d</blink> <code>e &lt; f</code>')).toEqual([
      'a ', { kind: 'bold', children: ['b ', { kind: 'italic', children: ['c'] }] }, ' ', 'd', ' ', { kind: 'code', children: ['e < f'] },
    ]);
  });

  it('keeps the spaces, entities and language of a code block', () => {
    const html = '<p>Try this:</p><pre><code class="language-swift">func greet() {\n    print("a &lt; b &amp;&amp; c")\n}\n</code></pre>';
    expect(parseRichText(html)).toEqual([
      { kind: 'paragraph', children: ['Try this:'] },
      { kind: 'codeBlock', language: 'swift', code: 'func greet() {\n    print("a < b && c")\n}' },
    ]);
  });

  it('reads spoilers with and without a reason', () => {
    expect(parseRichText('<span data-mx-spoiler="Movie ending">The butler</span><span data-mx-spoiler>hidden</span>')).toEqual([
      { kind: 'spoiler', reason: 'Movie ending', children: ['The butler'] },
      { kind: 'spoiler', reason: undefined, children: ['hidden'] },
    ]);
  });

  it('reads nested lists and where they start', () => {
    expect(parseRichText('<ol start="3">\n<li>Third<ul><li>Sub</li></ul></li>\n<li>Fourth</li></ol>')).toEqual([
      { kind: 'list', start: 3, items: [['Third', { kind: 'list', items: [['Sub']] }], ['Fourth']] },
    ]);
    expect(parseRichText('<ol start="-99999999999"><li>x</li></ol>')).toMatchObject([{ start: 1 }]);
    expect(parseRichText('<ul><li>a</li><ul><li>b</li></ul></ul>')).toEqual([{ kind: 'list', items: [['a', { kind: 'list', items: [['b']] }]] }]);
  });

  it('limits a table and says so', () => {
    const cells = Array.from({ length: 30 }, (_, index) => `<td>c${index}</td>`).join('');
    const [table] = parseRichText(`<table><tr><th>Name</th></tr>${`<tr>${cells}</tr>`.repeat(80)}</table>`)!;
    if (typeof table === 'string' || table?.kind !== 'table') throw new Error('expected a table');
    expect(table.truncated).toBe(true);
    expect(table.rows).toHaveLength(50);
    expect(table.rows[0]!.cells).toEqual([{ isHeader: true, children: ['Name'] }]);
    expect(Math.max(...table.rows.map((row) => row.cells.length))).toBe(12);
  });

  it('has nothing for a message without text to show, so its plain text stands in', () => {
    for (const html of ['', '  <p> </p><br><hr>', '<script>alert(1)</script>', '<img src="https://evil.example/x.png">', '<mx-reply>quote</mx-reply>']) {
      expect(parseRichText(html), html).toBeNull();
    }
  });

  describe('against hostile HTML', () => {
    it('drops what runs, frames or quotes, with its content', () => {
      const html = `<mx-reply><blockquote>quoted</blockquote></mx-reply><script>exfil()</script><style>pixel.png</style>
        <iframe src="https://evil.example">inner</iframe><object>inner</object><svg><script>exfil()</script><a href="https://x.example">inner</a></svg>
        <math><mtext>inner</mtext></math><template>inner</template><b onclick="exfil()" style="position:fixed">kept</b>`;
      const nodes = parseRichText(html);
      expect(textOf(nodes).trim()).toBe('kept');
      expect(JSON.stringify(nodes)).not.toMatch(/exfil|pixel|quoted|inner|onclick|style|evil|fixed/);
    });

    it('keeps only the description of a picture, never its address', () => {
      const nodes = parseRichText('hi <img src="https://evil.example/t.png" onerror="alert(1)" alt=":cat:"><img src="mxc://halo.test/a">');
      expect(nodes).toEqual(['hi ', ':cat:']);
    });

    it.each([
      'javascript:alert(1)', 'JaVaScRiPt:alert(1)', ' \u0001javascript:alert(1)', 'java\nscript:alert(1)', 'java&#09;script:alert(1)',
      'data:text/html,<script>alert(1)</script>', 'vbscript:x', 'blob:https://halo.test/x', 'file:///etc/passwd', 'intent://x', '/relative', '//evil.example', '',
    ])('leaves only the text of a link to %j', (href) => {
      const nodes = parseRichText(`<a href="${href.replaceAll('"', '&quot;')}">Click</a>`);
      expect(nodes).toEqual(['Click']);
    });

    it('keeps web, mail and Matrix links', () => {
      for (const href of ['https://matrix.org/', 'http://example.org/?a=1&b=2', 'mailto:a@example.org', 'matrix:u/alice:halo.test', 'https://matrix.to/#/@bob:halo.test']) {
        expect(safeLink(href)).toBe(href);
      }
      expect(safeLink(null)).toBeNull();
    });

    it('never puts a link into a link', () => {
      const nodes = parseRichText('<a href="https://a.example"><table><tr><td><a href="https://b.example">x</a></td></tr></table></a>');
      expect(JSON.stringify(nodes).match(/"link"/g)).toHaveLength(1);
    });

    it('does not run or load anything while reading', () => {
      const flag = globalThis as { richTextRan?: boolean };
      parseRichText('<img src=x onerror="richTextRan = true"><script>richTextRan = true</script><svg onload="richTextRan = true"></svg>text');
      expect(flag.richTextRan).toBeUndefined();
    });

    it('flattens deep quotes and lists', () => {
      const nodes = parseRichText(`${'<blockquote>'.repeat(40)}leaf${'</blockquote>'.repeat(40)}`);
      expect(kinds(nodes).filter((kind) => kind === 'quote')).toHaveLength(6);
      expect(textOf(nodes)).toBe('leaf');
      expect(textOf(parseRichText(`${'<ul><li>'.repeat(20)}leaf${'</li></ul>'.repeat(20)}`))).toBe('leaf');
    });

    it('gives up on HTML nobody writes: too long, too deep, too many pieces', () => {
      expect(parseRichText('x'.repeat(65_537))).toBeNull();
      expect(parseRichText(`${'<ul><li>'.repeat(150)}leaf`)).toBeNull();
      expect(parseRichText(`<pre>${'<b>'.repeat(150)}leaf`)).toBeNull();
      expect(parseRichText('a<br>'.repeat(3_000))).toBeNull();
    });

    it('does not even parse HTML with too many tags, which would freeze the page', () => {
      const parse = vi.spyOn(DOMParser.prototype, 'parseFromString');
      expect(parseRichText('<a><div>'.repeat(8_000))).toBeNull();
      expect(parse).not.toHaveBeenCalled();
      parse.mockRestore();
    });

    it('survives broken markup', () => {
      expect(textOf(parseRichText('a < b <b>c <i>d</b> e</i> <a href="https://x.example'))).toContain('a < b c d e');
      expect(textOf(parseRichText('</p></div><td>x</td>&notanentity; &#x0; <!-- <b>no</b> -->'))).not.toContain('no</b>');
    });
  });
});
