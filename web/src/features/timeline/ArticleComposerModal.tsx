import { useRef, useState } from 'react';
import { Bold, Code, Heading2, Italic, Link2, List, ListOrdered, Quote, Strikethrough } from 'lucide-react';
import { Button } from '@/components/ui/button';
import { Dialog, DialogContent, DialogDescription, DialogHeader, DialogTitle } from '@/components/ui/dialog';
import { formatOutgoingMessage } from '@/domain/outgoingRichText';
import { FormattedText } from './FormattedText';

const MAX_ARTICLE_CHARS = 20_000;

interface ArticleComposerModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSend: (markdown: string) => Promise<void>;
}

export function ArticleComposerModal({ open, onOpenChange, onSend }: ArticleComposerModalProps) {
  const [text, setText] = useState('');
  const [mode, setMode] = useState<'write' | 'preview'>('write');
  const [busy, setBusy] = useState(false);
  const textareaRef = useRef<HTMLTextAreaElement>(null);

  function wrap(before: string, after = before) {
    const el = textareaRef.current;
    if (!el) return;
    const start = el.selectionStart;
    const end = el.selectionEnd;
    const selected = text.slice(start, end) || 'text';
    const next = `${text.slice(0, start)}${before}${selected}${after}${text.slice(end)}`;
    setText(next.slice(0, MAX_ARTICLE_CHARS));
    requestAnimationFrame(() => {
      el.focus();
      el.setSelectionRange(start + before.length, start + before.length + selected.length);
    });
  }

  function prefixLine(prefix: string) {
    const el = textareaRef.current;
    if (!el) return;
    const start = el.selectionStart;
    const lineStart = text.lastIndexOf('\n', start - 1) + 1;
    const next = `${text.slice(0, lineStart)}${prefix}${text.slice(lineStart)}`;
    setText(next.slice(0, MAX_ARTICLE_CHARS));
    requestAnimationFrame(() => el.focus());
  }

  const preview = formatOutgoingMessage(text);

  async function handleSend() {
    if (!text.trim() || busy) return;
    setBusy(true);
    try {
      await onSend(text.trim());
      setText('');
      onOpenChange(false);
    } finally {
      setBusy(false);
    }
  }

  return (
    <Dialog open={open} onOpenChange={onOpenChange}>
      <DialogContent className="w-[min(96vw,720px)] max-h-[90vh] flex flex-col">
        <DialogHeader>
          <DialogTitle>Write Formatted Article</DialogTitle>
          <DialogDescription>
            Compose long-form Markdown with live preview (up to {MAX_ARTICLE_CHARS.toLocaleString()} characters).
          </DialogDescription>
        </DialogHeader>

        <div className="flex flex-wrap items-center justify-between gap-2 pb-2 border-b border-[var(--halo-border)]">
          <div className="flex gap-1">
            <Button size="small" variant={mode === 'write' ? 'accent' : 'secondary'} onClick={() => setMode('write')}>
              Write
            </Button>
            <Button size="small" variant={mode === 'preview' ? 'accent' : 'secondary'} onClick={() => setMode('preview')}>
              Preview
            </Button>
          </div>
          {mode === 'write' && (
            <div className="flex flex-wrap gap-0.5">
              <Button size="iconSm" variant="ghost" title="Heading" onClick={() => prefixLine('## ')}><Heading2 className="h-3.5 w-3.5" /></Button>
              <Button size="iconSm" variant="ghost" title="Bold" onClick={() => wrap('**')}><Bold className="h-3.5 w-3.5" /></Button>
              <Button size="iconSm" variant="ghost" title="Italic" onClick={() => wrap('*')}><Italic className="h-3.5 w-3.5" /></Button>
              <Button size="iconSm" variant="ghost" title="Strikethrough" onClick={() => wrap('~~')}><Strikethrough className="h-3.5 w-3.5" /></Button>
              <Button size="iconSm" variant="ghost" title="Link" onClick={() => wrap('[', '](https://)')}><Link2 className="h-3.5 w-3.5" /></Button>
              <Button size="iconSm" variant="ghost" title="Bullet list" onClick={() => prefixLine('- ')}><List className="h-3.5 w-3.5" /></Button>
              <Button size="iconSm" variant="ghost" title="Numbered list" onClick={() => prefixLine('1. ')}><ListOrdered className="h-3.5 w-3.5" /></Button>
              <Button size="iconSm" variant="ghost" title="Quote" onClick={() => prefixLine('> ')}><Quote className="h-3.5 w-3.5" /></Button>
              <Button size="iconSm" variant="ghost" title="Inline code" onClick={() => wrap('`')}><Code className="h-3.5 w-3.5" /></Button>
            </div>
          )}
        </div>

        {mode === 'write' ? (
          <textarea
            ref={textareaRef}
            value={text}
            onChange={(e) => setText(e.target.value.slice(0, MAX_ARTICLE_CHARS))}
            rows={14}
            placeholder="Write your article in Markdown…"
            className="w-full flex-1 min-h-[260px] rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-3 font-mono text-sm focus:outline-none focus:border-[var(--halo-accent)]"
          />
        ) : (
          <div className="min-h-[260px] max-h-[50vh] overflow-y-auto rounded-[var(--halo-radius-medium)] border border-[var(--halo-border)] bg-[var(--halo-bg-secondary)] p-4 text-sm">
            {text.trim() ? (
              <FormattedText html={preview.formattedBody} body={preview.body} />
            ) : (
              <span className="text-[var(--halo-text-secondary)]">Nothing to preview yet.</span>
            )}
          </div>
        )}

        <div className="flex items-center justify-between pt-2">
          <span className="text-[11px] text-[var(--halo-text-secondary)] tabular-nums">
            {text.length.toLocaleString()} / {MAX_ARTICLE_CHARS.toLocaleString()}
          </span>
          <div className="flex gap-2">
            <Button variant="secondary" size="compact" onClick={() => onOpenChange(false)}>Cancel</Button>
            <Button variant="accent" size="compact" disabled={busy || !text.trim()} onClick={() => void handleSend()}>
              Send Article
            </Button>
          </div>
        </div>
      </DialogContent>
    </Dialog>
  );
}
