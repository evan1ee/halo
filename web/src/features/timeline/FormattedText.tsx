import { Fragment, useMemo, useState, type MouseEvent, type ReactNode } from 'react';
import { EyeOff } from 'lucide-react';
import { parseMatrixLink, type MatrixLinkTarget } from '@/domain/matrixLink';
import { parseRichText, type RichNode } from '@/domain/richText';
import { useMedia } from './useMedia';

/** A message's text: with its formatting when the sender gave any that may be shown, else plain. */
export function FormattedText({
  html,
  body,
  onMatrixLink,
}: {
  html?: string;
  body: string;
  onMatrixLink?: (target: MatrixLinkTarget) => void;
}) {
  const nodes = useMemo(() => (html === undefined ? null : parseRichText(html)), [html]);
  if (!nodes) return <span className="whitespace-pre-wrap">{body}</span>;
  // Inline, so the time can follow on the same line as it does after plain text.
  if (!hasBlocks(nodes)) return <span>{render(nodes, onMatrixLink)}</span>;
  return <div className="space-y-1.5">{render(nodes, onMatrixLink)}</div>;
}

const BLOCKS = new Set(['paragraph', 'quote', 'heading', 'codeBlock', 'list', 'table', 'divider']);

function hasBlocks(nodes: RichNode[]): boolean {
  return nodes.some((node) => typeof node !== 'string' && BLOCKS.has(node.kind));
}

/** Every node becomes an element made here: nothing the sender wrote is ever markup. */
function render(nodes: RichNode[], onMatrixLink?: (target: MatrixLinkTarget) => void): ReactNode {
  return nodes.map((node, index) => (
    <Fragment key={index}>{typeof node === 'string' ? node : renderNode(node, onMatrixLink)}</Fragment>
  ));
}

function renderNode(node: Exclude<RichNode, string>, onMatrixLink?: (target: MatrixLinkTarget) => void): ReactNode {
  switch (node.kind) {
    case 'lineBreak':
      return <br />;
    case 'divider':
      return <hr className="border-[var(--halo-border-strong)]" />;
    case 'bold':
      return <strong>{render(node.children, onMatrixLink)}</strong>;
    case 'italic':
      return <em>{render(node.children, onMatrixLink)}</em>;
    case 'strike':
      return <s>{render(node.children, onMatrixLink)}</s>;
    case 'underline':
      return <u>{render(node.children, onMatrixLink)}</u>;
    case 'code':
      return <code className="rounded bg-[var(--halo-secondary-bg)] px-1 py-0.5 font-mono text-[0.9em]">{render(node.children, onMatrixLink)}</code>;
    case 'link': {
      const matrixTarget = onMatrixLink ? parseMatrixLink(node.href) : null;
      return (
        // The title shows where a link really goes, whatever its text says.
        <a
          href={node.href}
          title={node.href}
          target="_blank"
          rel="noopener noreferrer"
          onClick={
            matrixTarget && onMatrixLink
              ? (e) => {
                  e.preventDefault();
                  onMatrixLink(matrixTarget);
                }
              : undefined
          }
          className="text-[var(--halo-accent)] underline underline-offset-2 break-words"
        >
          {render(node.children, onMatrixLink)}
        </a>
      );
    }
    case 'spoiler':
      return <Spoiler reason={node.reason}>{render(node.children, onMatrixLink)}</Spoiler>;
    case 'emoticon':
      return <InlineEmoticon mxcUrl={node.mxcUrl} alt={node.alt} />;
    case 'paragraph':
      return <div>{render(node.children, onMatrixLink)}</div>;
    case 'heading':
      return (
        <div role="heading" aria-level={node.level} className={node.level <= 2 ? 'text-base font-semibold' : 'font-semibold'}>
          {render(node.children, onMatrixLink)}
        </div>
      );
    case 'quote':
      return (
        <blockquote className="space-y-1.5 border-l-2 border-[var(--halo-accent)] pl-2.5 text-[var(--halo-text-secondary)]">
          {render(node.children, onMatrixLink)}
        </blockquote>
      );
    case 'codeBlock':
      return (
        <div className="overflow-hidden rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-primary)]">
          {node.language && (
            <div className="truncate border-b border-[var(--halo-border)] px-2.5 py-1 text-[11px] font-medium text-[var(--halo-text-secondary)]">{node.language}</div>
          )}
          <pre tabIndex={0} className="overflow-x-auto px-2.5 py-2 font-mono text-xs"><code>{node.code}</code></pre>
        </div>
      );
    case 'list': {
      const items = node.items.map((item, index) => <li key={index}>{render(item, onMatrixLink)}</li>);
      return node.start === undefined ? (
        <ul className="list-disc space-y-0.5 pl-5">{items}</ul>
      ) : (
        <ol start={node.start} className="list-decimal space-y-0.5 pl-6">{items}</ol>
      );
    }
    case 'table':
      return (
        <div>
          <div tabIndex={0} className="overflow-x-auto rounded-[var(--halo-radius-small)] border border-[var(--halo-border)]">
            <table className="min-w-full border-collapse text-xs">
              <tbody>
                {node.rows.map(({ cells }, row) => (
                  <tr key={row} className="border-b border-[var(--halo-border)] last:border-b-0">
                    {cells.map(({ isHeader, children }, column) => {
                      const Cell = isHeader ? 'th' : 'td';
                      return <Cell key={column} className="min-w-16 max-w-52 px-2.5 py-1 text-left align-top">{render(children, onMatrixLink)}</Cell>;
                    })}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
          {node.truncated && <div className="mt-0.5 text-[11px] text-[var(--halo-text-secondary)]">Table truncated</div>}
        </div>
      );
  }
}

/** Hidden text isn't on the page at all until someone asks for it, so a screen reader or a search doesn't give it away. */
function Spoiler({ reason, children }: { reason?: string; children: ReactNode }) {
  const [shown, setShown] = useState(false);
  const toggle = (event: MouseEvent) => {
    event.preventDefault(); // In a link, a click here must not open it.
    setShown(!shown);
  };
  const title = reason ? `Spoiler: ${reason}` : 'Spoiler';
  const style = 'inline-flex items-center gap-1 rounded-md border border-[var(--halo-border-strong)] bg-[var(--halo-bg-secondary)] px-1.5 text-xs cursor-pointer';
  if (!shown) {
    return (
      <button type="button" aria-expanded={false} onClick={toggle} className={`${style} border-dashed`}>
        <EyeOff className="h-3 w-3 shrink-0" aria-hidden /> {title}
      </button>
    );
  }
  return (
    <>
      <button type="button" aria-expanded title="Hide" onClick={toggle} className={style}>{title}</button> {children}
    </>
  );
}

function InlineEmoticon({ mxcUrl, alt }: { mxcUrl: string; alt: string }) {
  const { state } = useMedia({ source: { kind: 'plain', url: mxcUrl } });
  const url = state && 'opened' in state && state.opened.type.startsWith('image/') ? state.opened.url : null;
  if (!url) return <span>{alt}</span>;
  return <img src={url} alt={alt} title={alt} className="inline-block h-5 w-5 align-text-bottom object-contain" loading="lazy" />;
}
