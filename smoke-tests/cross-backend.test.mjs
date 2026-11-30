// One todo item handed from backend to backend: every operation goes to a different backend, and each
// must see what the one before it stored. Runs only when all four backends are in this run.

import assert from 'node:assert/strict';
import { test } from 'node:test';

import { assertResponse, assertTodoItem } from './lib/assertions.mjs';
import { allBackendsSelected, backend, call, cleanUp, uniqueTitle } from './lib/targets.mjs';

const dotnet = backend('dotnet');
const node = backend('node');
const rust = backend('rust');
const go = backend('go');

test('a todo item created on one backend is read, replaced, patched and deleted on the others', {
  skip: !allBackendsSelected && 'needs all four backends (run without TARGET)',
}, async (t) => {
  let id;
  t.after(() => id && cleanUp(dotnet, [id]));

  const body = { title: uniqueTitle('cross'), description: 'Created on dotnet', priority: 'high', dueDate: '2026-12-31' };
  const created = await call(dotnet, 'POST', '/api/v1/todos', { json: body });
  id = created.body?.id; // before any check, so a failed check still cleans up
  assertResponse(dotnet, created, 201);
  const path = `/api/v1/todos/${id}`;

  const readOnNode = await call(node, 'GET', path);
  assertResponse(node, readOnNode, 200);
  assert.deepEqual(readOnNode.body, created.body, 'node should read exactly what dotnet stored');

  const replacement = { title: uniqueTitle('cross replaced'), priority: 'low', isCompleted: false, dueDate: '2027-01-15' };
  const replacedOnRust = await call(rust, 'PUT', path, { json: replacement });
  assertResponse(rust, replacedOnRust, 200);
  assertTodoItem(replacedOnRust.body, { ...replacement, id, description: null, createdAt: created.body.createdAt });

  const patchedOnGo = await call(go, 'PATCH', path, { json: { isCompleted: true, description: 'Patched on go' } });
  assertResponse(go, patchedOnGo, 200);
  assertTodoItem(patchedOnGo.body, { ...replacement, id, isCompleted: true, description: 'Patched on go' });

  const readOnDotnet = await call(dotnet, 'GET', path);
  assertResponse(dotnet, readOnDotnet, 200);
  assert.deepEqual(readOnDotnet.body, patchedOnGo.body, 'dotnet should read exactly what go stored');

  const deletedOnNode = await call(node, 'DELETE', path);
  assertResponse(node, deletedOnNode, 204, null);

  const goneOnRust = await call(rust, 'GET', path);
  assertResponse(rust, goneOnRust, 404, 'application/problem+json');
  id = undefined;
});
