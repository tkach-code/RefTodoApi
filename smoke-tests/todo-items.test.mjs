// Every todo item operation, once, with a valid request, against each target in this run.
// Each test creates its own todo items and deletes them, so the seed is never touched or relied on.
// Through the gateway this file sends 25 requests to /api/v1: keep it under 30 (rate limit 60/min).

import assert from 'node:assert/strict';
import { after, describe, test } from 'node:test';

import { DEFAULTS, assertResponse, assertTodoItem } from './lib/assertions.mjs';
import { call, cleanUp, targets, uniqueTitle } from './lib/targets.mjs';

for (const target of targets) {
  describe(`todo items on ${target.name}`, () => {
    // Ids created and not yet deleted. If a test fails halfway, `after` removes what it left behind.
    const leftovers = new Set();

    async function create(body) {
      const response = await call(target, 'POST', '/api/v1/todos', { json: body });
      // Record it before checking anything, so a failed check still leaves nothing behind.
      if (response.body?.id) leftovers.add(response.body.id);
      assertResponse(target, response, 201);
      return response;
    }

    async function remove(id) {
      const response = await call(target, 'DELETE', `/api/v1/todos/${id}`);
      assertResponse(target, response, 204, null);
      leftovers.delete(id);
      return response;
    }

    after(() => cleanUp(target, leftovers));

    test('POST creates a todo item with every field, and GET at Location returns it', async () => {
      const body = {
        title: uniqueTitle('create'),
        description: 'All fields set',
        priority: 'high',
        isCompleted: true,
        dueDate: '2026-12-31',
      };

      const created = await create(body);
      assertTodoItem(created.body, body);
      assert.equal(created.body.createdAt, created.body.updatedAt);
      assert.equal(created.headers.get('location'), `/api/v1/todos/${created.body.id}`);

      const fetched = await call(target, 'GET', created.headers.get('location'));
      assertResponse(target, fetched, 200);
      assert.deepEqual(fetched.body, created.body);

      await remove(created.body.id);
    });

    test('POST with only a title fills in the defaults', async () => {
      const title = uniqueTitle('defaults');
      const created = await create({ title });
      assertTodoItem(created.body, { title, ...DEFAULTS });
      await remove(created.body.id);
    });

    test('GET by id returns the todo item', async () => {
      const created = await create({ title: uniqueTitle('get'), priority: 'low' });

      const fetched = await call(target, 'GET', `/api/v1/todos/${created.body.id}`);
      assertResponse(target, fetched, 200);
      assert.deepEqual(fetched.body, created.body);

      await remove(created.body.id);
    });

    test('GET list pages through todo items, newest first', async () => {
      const older = await create({ title: uniqueTitle('list older') });
      const newer = await create({ title: uniqueTitle('list newer') });
      const ours = new Set([older.body.id, newer.body.id]);

      // The two newest todo items are the two just created (newest first: createdAt, then id).
      const first = await call(target, 'GET', '/api/v1/todos?page=1&pageSize=2');
      assertResponse(target, first, 200);
      assert.equal(first.body.page, 1);
      assert.equal(first.body.pageSize, 2);
      assert.ok(first.body.totalItems >= 2);
      assert.equal(first.body.totalPages, Math.ceil(first.body.totalItems / 2));
      assert.deepEqual(new Set(first.body.items.map((item) => item.id)), ours);

      // Page 2 with one per page is the second of them.
      const second = await call(target, 'GET', '/api/v1/todos?page=2&pageSize=1');
      assertResponse(target, second, 200);
      assert.equal(second.body.page, 2);
      assert.equal(second.body.items.length, 1);
      assert.ok(ours.has(second.body.items[0].id), 'page 2 should hold the other new todo item');
      assert.notEqual(second.body.items[0].id, first.body.items[0].id);

      await remove(older.body.id);
      await remove(newer.body.id);
    });

    test('PUT replaces the todo item, resetting fields left out', async () => {
      const created = await create({
        title: uniqueTitle('replace'),
        description: 'Will be reset',
        priority: 'high',
        isCompleted: true,
        dueDate: '2026-12-31',
      });
      const replacement = { title: uniqueTitle('replaced'), priority: 'low' };

      const replaced = await call(target, 'PUT', `/api/v1/todos/${created.body.id}`, { json: replacement });
      assertResponse(target, replaced, 200);
      assertTodoItem(replaced.body, { ...DEFAULTS, ...replacement, id: created.body.id });
      assert.equal(replaced.body.createdAt, created.body.createdAt);

      const fetched = await call(target, 'GET', `/api/v1/todos/${created.body.id}`);
      assertResponse(target, fetched, 200);
      assert.deepEqual(fetched.body, replaced.body);

      await remove(created.body.id);
    });

    test('PATCH changes only the fields sent, and null clears a field', async () => {
      const body = {
        title: uniqueTitle('patch'),
        description: 'Will be cleared',
        priority: 'medium',
        isCompleted: false,
        dueDate: '2026-12-31',
      };
      const created = await create(body);
      const path = `/api/v1/todos/${created.body.id}`;

      // A field sent changes; fields left out stay as they were.
      const completed = await call(target, 'PATCH', path, {
        json: { isCompleted: true },
        contentType: 'application/merge-patch+json',
      });
      assertResponse(target, completed, 200);
      assertTodoItem(completed.body, { ...body, isCompleted: true });

      // null clears; plain application/json is accepted too.
      const cleared = await call(target, 'PATCH', path, { json: { description: null, dueDate: null } });
      assertResponse(target, cleared, 200);
      assertTodoItem(cleared.body, { ...body, isCompleted: true, description: null, dueDate: null });

      await remove(created.body.id);
    });

    test('DELETE removes the todo item, and GET then answers 404', async () => {
      const created = await create({ title: uniqueTitle('delete') });

      const deleted = await remove(created.body.id);
      assert.equal(deleted.text, '');

      const gone = await call(target, 'GET', `/api/v1/todos/${created.body.id}`);
      assertResponse(target, gone, 404, 'application/problem+json');
    });
  });
}
