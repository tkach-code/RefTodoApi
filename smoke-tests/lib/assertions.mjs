// Checks shared by the test files. Deliberately loose on formats: the contract suite owns those.

import assert from 'node:assert/strict';

import { BACKENDS } from './targets.mjs';

const ISO_UTC = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/;
/** What the contract sends with every success body (errors are application/problem+json). */
export const JSON_TYPE = 'application/json; charset=utf-8';
const UUID =/^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[0-9a-f]{4}-[0-9a-f]{12}$/;

/**
 * Status, Content-Type and which backend answered: directly, X-Backend must be the target's own
 * name; through the gateway, any of the four.
 */
export function assertResponse(target, response, status, contentType = JSON_TYPE) {
  assert.equal(response.status, status, `expected ${status}, got ${response.status}: ${response.text}`);
  if (contentType) assert.equal(response.headers.get('content-type'), contentType);

  const answeredBy = response.headers.get('x-backend');
  if (target.isGateway) {
    assert.ok(BACKENDS.includes(answeredBy), `X-Backend should be one of the backends, got ${answeredBy}`);
  } else {
    assert.equal(answeredBy, target.name, `X-Backend should be ${target.name}: is the right backend on this port?`);
  }
}

/** A todo item as the API returns it, carrying exactly the values in `expected`. */
export function assertTodoItem(item, expected) {
  assert.match(item.id, UUID, 'id should be a lowercase UUIDv7');
  assert.match(item.createdAt, ISO_UTC);
  assert.match(item.updatedAt, ISO_UTC);
  assert.ok(item.updatedAt >= item.createdAt, 'updatedAt should not be before createdAt');
  for (const [field, value] of Object.entries(expected)) {
    assert.deepEqual(item[field], value, `${field}`);
  }
}

/** The defaults the contract gives a todo item for fields left out of POST and PUT. */
export const DEFAULTS = { description: null, priority: 'medium', isCompleted: false, dueDate: null };
