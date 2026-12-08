import {
  buildInteractiveRootContent,
  buildInteractiveUpdateContent,
  isValidIsoDate,
  isValidItemId,
  isValidMatrixUserId,
  selectInteractiveOperations,
  type DecodedInteractiveEvent,
} from './envelope';

export const LIST_KIND = 'organize.list';
export const LIST_MAX_ITEMS = 100;
export const LIST_MAX_TEXT_LENGTH = 200;

export type ListMode = 'checklist' | 'todo';

export interface ListItem {
  id: string;
  text: string;
  creator: string;
  checked: boolean;
  checkedBy?: string;
  assignee?: string;
  due?: string;
}

export interface ListState {
  eventId: string;
  title: string;
  mode: ListMode;
  creator: string;
  closed: boolean;
  items: ListItem[];
  usedIds: Set<string>;
}

function parseRawItem(
  raw: unknown,
  creator: string,
): ListItem | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  const id = typeof obj.id === 'string' ? obj.id : '';
  const text = typeof obj.text === 'string' ? obj.text.trim() : '';
  if (!isValidItemId(id) || text.length === 0 || text.length > LIST_MAX_TEXT_LENGTH) {
    return null;
  }
  let assignee: string | undefined;
  if (obj.assignee !== undefined && obj.assignee !== null) {
    if (typeof obj.assignee !== 'string' || !isValidMatrixUserId(obj.assignee)) return null;
    assignee = obj.assignee;
  }
  let due: string | undefined;
  if (obj.due !== undefined && obj.due !== null) {
    if (typeof obj.due !== 'string' || !isValidIsoDate(obj.due)) return null;
    due = obj.due;
  }
  return { id, text, creator, checked: false, assignee, due };
}

export function reduceList(
  root: DecodedInteractiveEvent,
  candidates: DecodedInteractiveEvent[],
): ListState | null {
  if (root.envelope.kind !== LIST_KIND || root.envelope.version !== 1) return null;
  const data = root.envelope.data;
  const title = typeof data.title === 'string' ? data.title.trim() : '';
  const mode = data.mode === 'checklist' || data.mode === 'todo' ? data.mode : null;
  if (!title || title.length > LIST_MAX_TEXT_LENGTH || !mode || !Array.isArray(data.items)) {
    return null;
  }
  if (data.items.length > LIST_MAX_ITEMS) return null;

  const items: ListItem[] = [];
  const usedIds = new Set<string>();
  for (const rawItem of data.items) {
    const parsed = parseRawItem(rawItem, root.sender);
    if (!parsed || usedIds.has(parsed.id)) return null;
    usedIds.add(parsed.id);
    items.push(parsed);
  }

  const state: ListState = {
    eventId: root.eventId,
    title,
    mode,
    creator: root.sender,
    closed: false,
    items,
    usedIds,
  };

  const ops = selectInteractiveOperations(root, candidates);
  for (const opEv of ops) {
    const op = opEv.envelope.op!;
    const opData = opEv.envelope.data;
    const sender = opEv.sender;

    if (op === 'list.close') {
      if (sender === state.creator && !state.closed) {
        state.closed = true;
      }
      continue;
    }
    if (op === 'list.reopen') {
      if (sender === state.creator && state.closed) {
        state.closed = false;
      }
      continue;
    }

    if (state.closed) continue;

    if (op === 'item.add') {
      if (state.items.length >= LIST_MAX_ITEMS) continue;
      const parsed = parseRawItem(opData.item, sender);
      if (!parsed || state.usedIds.has(parsed.id)) continue;
      state.usedIds.add(parsed.id);
      state.items.push(parsed);
    } else if (op === 'item.check') {
      const id = typeof opData.item === 'string' ? opData.item : '';
      const checked = typeof opData.checked === 'boolean' ? opData.checked : null;
      if (checked === null) continue;
      const target = state.items.find((i) => i.id === id);
      if (!target) continue;
      target.checked = checked;
      target.checkedBy = checked ? sender : undefined;
    } else if (op === 'item.edit') {
      const id = typeof opData.item === 'string' ? opData.item : '';
      const text = typeof opData.text === 'string' ? opData.text.trim() : '';
      if (!text || text.length > LIST_MAX_TEXT_LENGTH) continue;
      const target = state.items.find((i) => i.id === id);
      if (!target) continue;
      if (sender !== state.creator && sender !== target.creator) continue;
      target.text = text;
    } else if (op === 'item.remove') {
      const id = typeof opData.item === 'string' ? opData.item : '';
      const idx = state.items.findIndex((i) => i.id === id);
      if (idx === -1) continue;
      const target = state.items[idx]!;
      if (sender !== state.creator && sender !== target.creator) continue;
      state.items.splice(idx, 1);
      // Tombstone preserved in usedIds
    } else if (op === 'item.assign') {
      const id = typeof opData.item === 'string' ? opData.item : '';
      const target = state.items.find((i) => i.id === id);
      if (!target) continue;
      const rawAssignee = opData.assignee;
      if (rawAssignee === null || rawAssignee === undefined) {
        if (sender === state.creator || target.assignee === sender) {
          target.assignee = undefined;
        }
      } else if (typeof rawAssignee === 'string' && isValidMatrixUserId(rawAssignee)) {
        if (sender === state.creator || rawAssignee === sender) {
          target.assignee = rawAssignee;
        }
      }
    } else if (op === 'item.due') {
      const id = typeof opData.item === 'string' ? opData.item : '';
      const target = state.items.find((i) => i.id === id);
      if (!target) continue;
      if (sender !== state.creator && sender !== target.creator) continue;
      const rawDue = opData.due;
      if (rawDue === null || rawDue === undefined) {
        target.due = undefined;
      } else if (typeof rawDue === 'string' && isValidIsoDate(rawDue)) {
        target.due = rawDue;
      }
    }
  }

  return state;
}

export function buildListRootContent(params: {
  title: string;
  mode: ListMode;
  items: Array<{ id: string; text: string; assignee?: string; due?: string }>;
}): Record<string, unknown> {
  const icon = params.mode === 'todo' ? '📋' : '☑️';
  const lines = params.items.map((i) => `- [ ] ${i.text}`);
  const body = [`${icon} ${params.title}`, ...lines].join('\n');
  return buildInteractiveRootContent({
    kind: LIST_KIND,
    data: {
      title: params.title.trim(),
      mode: params.mode,
      items: params.items.map((i) => ({
        id: i.id,
        text: i.text.trim(),
        ...(i.assignee ? { assignee: i.assignee } : {}),
        ...(i.due ? { due: i.due } : {}),
      })),
    },
    body,
  });
}

export function buildListOp(params: {
  rootEventId: string;
  op: 'item.add' | 'item.check' | 'item.edit' | 'item.remove' | 'item.assign' | 'item.due' | 'list.close' | 'list.reopen';
  opId: string;
  data: Record<string, unknown>;
  notify?: { body: string; mentions?: string[] };
}): { eventType: string; content: Record<string, unknown> } {
  return buildInteractiveUpdateContent({
    kind: LIST_KIND,
    rootEventId: params.rootEventId,
    op: params.op,
    opId: params.opId,
    data: params.data,
    notify: params.notify,
  });
}
