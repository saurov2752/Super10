// End-to-end integration test: boot the server in-process, create a match over REST,
// connect a scorer and a viewer over WebSocket, score balls, and assert the viewer
// receives live state. Run: npm test
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { WebSocket } from 'ws';

const PORT = 8799;
const BASE = `http://localhost:${PORT}`;

function waitFor(ws: WebSocket, predicate: (m: any) => boolean, timeoutMs = 3000): Promise<any> {
  return new Promise((resolve, reject) => {
    const to = setTimeout(() => reject(new Error('timeout waiting for message')), timeoutMs);
    const onMsg = (raw: any) => {
      const m = JSON.parse(raw.toString());
      if (predicate(m)) { clearTimeout(to); ws.off('message', onMsg); resolve(m); }
    };
    ws.on('message', onMsg);
  });
}
const open = (ws: WebSocket) => new Promise<void>((res) => ws.once('open', () => res()));

async function main() {
  const srv = spawn('node', ['--experimental-strip-types', 'src/server.ts'], {
    env: { ...process.env, PORT: String(PORT) },
    stdio: 'inherit',
  });
  // give it a moment to bind
  await new Promise((r) => setTimeout(r, 800));

  try {
    // 1) login
    const login = await (await fetch(`${BASE}/auth/login`, {
      method: 'POST', headers: { 'content-type': 'application/json' },
      body: JSON.stringify({ email: 'scorer@test.com', name: 'Scorer' }),
    })).json();
    assert.ok(login.token, 'got token');

    // 2) create a match
    const config = {
      maxOvers: 20,
      battingOrder: [
        { id: 'p1', name: 'Tamim' }, { id: 'p2', name: 'Liton' }, { id: 'p3', name: 'Shanto' },
      ],
      bowlers: [{ id: 'b1', name: 'Taskin' }, { id: 'b2', name: 'Mustafiz' }],
    };
    const opening = { strikerId: 'p1', nonStrikerId: 'p2', bowlerId: 'b1' };
    const created = await (await fetch(`${BASE}/matches`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${login.token}` },
      body: JSON.stringify({ config, opening }),
    })).json();
    assert.ok(created.matchId && created.overlayToken && created.publicSlug, 'match created');
    console.log('  match:', created.matchId, 'overlay:', created.overlayToken.slice(0, 8), 'slug:', created.publicSlug);

    // 3) connect viewer (overlay, read-only) and scorer
    const viewer = new WebSocket(`ws://localhost:${PORT}/ws?role=viewer&token=${created.overlayToken}`);
    await open(viewer);
    const first = await waitFor(viewer, (m) => m.type === 'state');
    assert.equal(first.state.totalRuns, 0, 'viewer gets initial state');

    const scorer = new WebSocket(`ws://localhost:${PORT}/ws?role=scorer&matchId=${created.matchId}&auth=${login.token}`);
    await open(scorer);
    await waitFor(scorer, (m) => m.type === 'state');

    // 4) score: 4, then 6 — viewer should see 10
    scorer.send(JSON.stringify({ type: 'ball', delivery: { outcome: 'runs', runs: 4 } }));
    let s = await waitFor(viewer, (m) => m.type === 'state' && m.state.totalRuns === 4);
    assert.equal(s.state.totalRuns, 4, 'viewer sees 4 live');

    scorer.send(JSON.stringify({ type: 'ball', delivery: { outcome: 'runs', runs: 6 } }));
    s = await waitFor(viewer, (m) => m.type === 'state' && m.state.totalRuns === 10);
    assert.equal(s.state.totalRuns, 10, 'viewer sees 10 live');
    assert.equal(s.state.strikerId, 'p1', 'strike correct after 4 then 6');

    // 5) undo — viewer should see 4 again
    scorer.send(JSON.stringify({ type: 'undo' }));
    s = await waitFor(viewer, (m) => m.type === 'state' && m.state.totalRuns === 4);
    assert.equal(s.state.totalRuns, 4, 'undo reflected live');

    // 6) invalid ball → scorer gets an error, state unchanged
    scorer.send(JSON.stringify({ type: 'ball', delivery: { outcome: 'wide', runs: 0 } }));
    const err = await waitFor(scorer, (m) => m.type === 'error');
    assert.ok(err.error, 'invalid ball rejected: ' + err.error);

    // 7) REST read of public scorecard
    const pub = await (await fetch(`${BASE}/public/${created.publicSlug}`)).json();
    assert.equal(pub.state.totalRuns, 4, 'public scorecard matches');

    viewer.close(); scorer.close();
    console.log('\n✅ ALL INTEGRATION CHECKS PASSED');
  } finally {
    srv.kill('SIGKILL');
  }
}

main().then(() => process.exit(0)).catch((e) => { console.error('❌', e); process.exit(1); });
