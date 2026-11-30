import type { FastifyRequest } from 'fastify';
import { FieldErrors, Problems, type Problem } from './problems.ts';
import { readTodoItemRequest, validateTodoItemRequest, type TodoItemRequest } from './todo-item-request.ts';
import { Messages } from './validation-messages.ts';

// Request checks in the contract's order: path id (400) → Content-Type (415) → JSON object (400)
// → body rules (422). The handler checks existence (404) last.

type Result<T> = { ok: true; value: T } | { ok: false; problem: Problem };

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const MAX_INT32 = 2_147_483_647;

/** Canonical 8-4-4-4-12 form only; hex is case-insensitive and normalized to lowercase. */
export function parseId(request: FastifyRequest, raw: string): Result<string> {
  if (UUID.test(raw)) {
    return { ok: true, value: raw.toLowerCase() };
  }
  // Fastify's router matches "/api/v1/todos/" against "/:id" with an empty id. There is no item
  // segment at all, so this is the unknown route "/api/v1/todos/", not a malformed id.
  if (raw === '') {
    return { ok: false, problem: Problems.routeNotFound(request) };
  }
  const errors = new FieldErrors();
  errors.add('id', Messages.invalidUuid);
  return { ok: false, problem: Problems.badRequest(request, errors) };
}

/** ASCII digits only (no sign, spaces or decimal point), within 1..max. */
function parseBoundedInt(raw: unknown, max: number): number | null {
  // A repeated parameter (?page=1&page=2) arrives as an array; the first value counts.
  const value: unknown = Array.isArray(raw) ? (raw as unknown[])[0] : raw;
  if (typeof value !== 'string' || !/^\d+$/.test(value)) {
    return null;
  }
  const number = Number(value);
  return number >= 1 && number <= max ? number : null;
}

export function parsePaging(request: FastifyRequest): Result<{ page: number; pageSize: number }> {
  const query = request.query as Record<string, unknown>;
  const errors = new FieldErrors();
  let page = 1;
  let pageSize = 20;

  if (Object.hasOwn(query, 'page')) {
    const parsed = parseBoundedInt(query['page'], MAX_INT32);
    if (parsed === null) errors.add('page', Messages.pageInvalid);
    else page = parsed;
  }
  if (Object.hasOwn(query, 'pageSize')) {
    const parsed = parseBoundedInt(query['pageSize'], 100);
    if (parsed === null) errors.add('pageSize', Messages.pageSizeInvalid);
    else pageSize = parsed;
  }

  return errors.isEmpty ? { ok: true, value: { page, pageSize } } : { ok: false, problem: Problems.badRequest(request, errors) };
}

function mediaType(contentType: string | undefined): string | null {
  if (contentType === undefined) return null;
  const type = contentType.split(';', 1)[0]!.trim().toLowerCase();
  return type.length > 0 ? type : null;
}

/**
 * Content type, then JSON object, then both validation phases. The body arrives as the raw string the
 * catch-all content type parser kept (see app.ts), so all of this happens here, in contract order.
 */
export function readBody(
  request: FastifyRequest,
  options: { titleRequired: boolean; allowMergePatch: boolean },
): Result<TodoItemRequest> {
  const type = mediaType(request.headers['content-type']);
  const supported = type === 'application/json' || (options.allowMergePatch && type === 'application/merge-patch+json');
  if (!supported) {
    return { ok: false, problem: Problems.unsupportedMediaType(request) };
  }

  let body: unknown;
  try {
    body = JSON.parse(typeof request.body === 'string' ? request.body : '');
  } catch {
    return { ok: false, problem: Problems.invalidJson(request) };
  }
  if (typeof body !== 'object' || body === null || Array.isArray(body)) {
    return { ok: false, problem: Problems.notAnObject(request) };
  }

  const errors = new FieldErrors();
  const value = readTodoItemRequest(body as Record<string, unknown>, options.titleRequired, errors);
  validateTodoItemRequest(value, errors);
  return errors.isEmpty ? { ok: true, value } : { ok: false, problem: Problems.validation(request, errors) };
}
