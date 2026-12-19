// In-memory match store + engine application. The server is authoritative:
// it folds events with the SAME scoring engine the app uses (single source of truth).
// Swap this module for a Postgres-backed one later; the interface stays the same.

import { randomUUID } from 'node:crypto';
import {
  startInnings,
  scoreBall,
  undo,
} from '../../scoring-engine/src/index.ts';
import type {
  InningsConfig,
  InningsOpen,
  InningsState,
  Delivery,
} from '../../scoring-engine/src/index.ts';

export interface MatchRecord {
  id: string;
  overlayToken: string; // unguessable; used by the overlay (read-only)
  publicSlug: string; // used by the public scorecard (read-only)
  state: InningsState;
  createdAt: number;
}

const matches = new Map<string, MatchRecord>();
const byToken = new Map<string, string>();
const bySlug = new Map<string, string>();

function slug(): string {
  return Math.random().toString(36).slice(2, 8);
}

export function createMatch(config: InningsConfig, open: InningsOpen): MatchRecord {
  const id = randomUUID();
  const overlayToken = randomUUID().replace(/-/g, '');
  let publicSlug = slug();
  while (bySlug.has(publicSlug)) publicSlug = slug();
  const rec: MatchRecord = {
    id,
    overlayToken,
    publicSlug,
    state: startInnings(config, open),
    createdAt: Date.now(),
  };
  matches.set(id, rec);
  byToken.set(overlayToken, id);
  bySlug.set(publicSlug, id);
  return rec;
}

export function getById(id: string): MatchRecord | undefined {
  return matches.get(id);
}
export function getByToken(token: string): MatchRecord | undefined {
  const id = byToken.get(token);
  return id ? matches.get(id) : undefined;
}
export function getBySlug(s: string): MatchRecord | undefined {
  const id = bySlug.get(s);
  return id ? matches.get(id) : undefined;
}

export interface OpResult {
  ok: boolean;
  error?: string;
  state?: InningsState;
}

export function applyBall(id: string, d: Delivery): OpResult {
  const rec = matches.get(id);
  if (!rec) return { ok: false, error: 'match not found' };
  const r = scoreBall(rec.state, d);
  if (!r.ok) return { ok: false, error: r.error };
  rec.state = r.state;
  return { ok: true, state: rec.state };
}

export function applyUndo(id: string): OpResult {
  const rec = matches.get(id);
  if (!rec) return { ok: false, error: 'match not found' };
  const r = undo(rec.state);
  if (!r.ok) return { ok: false, error: r.error };
  rec.state = r.state;
  return { ok: true, state: rec.state };
}
