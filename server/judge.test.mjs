import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import Anthropic from '@anthropic-ai/sdk';
import { makeHandler, RULES, SCHEMA } from './judge.mjs';

const good = { decision: 'refuse', line: 'Essay first.', minutes: 0, reason: '', finished: [], removed: [], added: [], isBreak: false };
const id = (n) => `00000000-0000-0000-0000-${String(n).padStart(12, '0')}`;
const req = (b) => new Request('http://x/api/judge', { method: 'POST', body: typeof b === 'string' ? b : JSON.stringify(b) });
const fake = (reply) => { const calls = []; return { calls, beta: { messages: { create: async (p) => { calls.push(p); if (reply instanceof Error) throw reply; return reply; } } } }; };
const ok = (o) => ({ stop_reason: 'end_turn', content: [{ type: 'thinking', thinking: '' }, { type: 'text', text: JSON.stringify(o) }] });

test('returns the verdict and nothing extra', async () => {
  const r = await makeHandler(fake(ok({ ...good, secret: 1 })))(req({ situation: 'hi', device: id(1) }));
  assert.equal(r.status, 200); assert.deepEqual(await r.json(), good);
});
test('rejects bad requests without calling Claude', async () => {
  const c = fake(ok(good)), h = makeHandler(c);
  for (const b of ['{', {}, { situation: '', device: id(2) }, { situation: 'x', device: 'me' }, { situation: 'x'.repeat(8001), device: id(2) }, 'null']) assert.equal((await h(req(b))).status, 400);
  assert.equal(c.calls.length, 0);
});
test('anything but a finished answer becomes an error, never an unlock', async () => {
  for (const reply of [{ ...ok(good), stop_reason: 'refusal' }, { ...ok(good), stop_reason: 'schema_enforcement_failed' }, { ...ok(good), stop_reason: 'max_tokens' }, { stop_reason: 'end_turn', content: [{ type: 'text', text: '{"decision":"open"}' }] }, { stop_reason: 'end_turn', content: [] }, new Error('down')])
    assert.equal((await makeHandler(fake(reply))(req({ situation: 'x', device: id(3) }))).status, 502);
});
test('limits one phone per day and resets the next day', async () => {
  let t = new Date('2026-12-28T12:00:00Z'); const h = makeHandler(fake(ok(good)), { now: () => t }); let last;
  for (let i = 0; i < 61; i++) last = await h(req({ situation: 'x', device: id(4) }));
  assert.equal(last.status, 429); assert.equal((await h(req({ situation: 'x', device: id(5) }))).status, 200);
  t = new Date('2026-12-29T12:00:00Z'); assert.equal((await h(req({ situation: 'x', device: id(4) }))).status, 200);
});
test('the real SDK sends the request we expect', async () => {
  let sent; const c = new Anthropic({ apiKey: 'test', fetch: async (u, i) => { sent = { u: String(u), b: JSON.parse(i.body), h: new Headers(i.headers) }; return Response.json({ id: 'm', type: 'message', role: 'assistant', model: 'x', usage: {}, ...ok(good) }); } });
  assert.equal((await makeHandler(c)(req({ situation: 'x', device: id(6) }))).status, 200);
  assert.match(sent.u, /\/v1\/messages/); assert.equal(sent.b.model, 'claude-opus-5-6'); assert.equal(sent.b.output_config.effort, 'low'); assert.match(sent.h.get('anthropic-beta'), /server-side-fallback/); assert.equal(sent.b.betas, undefined);
});
test('the app and the server play by the same rules', () => {
  const swift = readFileSync(new URL('../App/AIJudges.swift', import.meta.url), 'utf8').match(/rules = """\n([\s\S]*?)\n\s*"""/)[1].split('\n').map((l) => l.replace(/^ {4}/, '')).join('\n');
  assert.equal(swift, RULES); assert.deepEqual(Object.keys(SCHEMA.properties).sort(), [...SCHEMA.required].sort());
});
