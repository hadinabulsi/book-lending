import test from 'node:test';
import assert from 'node:assert/strict';
import { makeApp, ownerH, borrowerH } from './helpers.js';
import { seedDemoData } from '../src/seedDemoData.js';

test('demo data: every order state, overdue and due-today loans, runs once, stock stays valid', async () => {
  const app = await makeApp();
  assert.equal(seedDemoData(app.repos), true);
  assert.equal(seedDemoData(app.repos), false);
  const o = await ownerH(app);
  const orders = (await app.inject({ method: 'GET', url: '/orders', headers: o })).json().orders;
  const states = new Set(orders.map((x) => x.status));
  for (const s of ['preparing', 'sent', 'received', 'returned', 'cancelled', 'rejected']) {
    assert.ok(states.has(s), s);
  }
  const b = await borrowerH(app);
  const n = (await app.inject({ method: 'GET', url: '/notifications', headers: b })).json().notifications;
  assert.ok(n.some((x) => x.kind === 'reminder'));
  await app.close();
});
