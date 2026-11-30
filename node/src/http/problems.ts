import type { FastifyReply, FastifyRequest } from 'fastify';

export const PROBLEM_CONTENT_TYPE = 'application/problem+json';
const TYPE_BASE = 'https://todo.example/problems/';

/** Compares strings by Unicode code point. The default sort() compares UTF-16 code units. */
export function compareCodePoints(a: string, b: string): number {
  const left = a[Symbol.iterator]();
  const right = b[Symbol.iterator]();
  for (;;) {
    const l = left.next();
    const r = right.next();
    if (l.done || r.done) {
      return (l.done ? 0 : 1) - (r.done ? 0 : 1);
    }
    const diff = l.value.codePointAt(0)! - r.value.codePointAt(0)!;
    if (diff !== 0) {
      return diff;
    }
  }
}

/** Field errors: one message per field (the first one recorded), listed in code point order. */
export class FieldErrors {
  readonly #errors = new Map<string, string>();

  get isEmpty(): boolean {
    return this.#errors.size === 0;
  }

  has(field: string): boolean {
    return this.#errors.has(field);
  }

  add(field: string, message: string): void {
    if (!this.#errors.has(field)) {
      this.#errors.set(field, message);
    }
  }

  entries(): [string, string][] {
    return [...this.#errors].sort(([a], [b]) => compareCodePoints(a, b));
  }
}

export interface Problem {
  readonly status: number;
  readonly type: string;
  readonly title: string;
  readonly detail: string;
  readonly instance: string;
  readonly errors?: FieldErrors;
}

/**
 * Serialized by hand rather than with JSON.stringify(object): a JS object always lists integer-like
 * keys ("9", "10") first in numeric order, which would break the contract's code point order for
 * `errors`. Field order follows the contract: type, title, status, detail, instance, errors.
 */
export function serializeProblem(problem: Problem): string {
  const head = JSON.stringify({
    type: problem.type,
    title: problem.title,
    status: problem.status,
    detail: problem.detail,
    instance: problem.instance,
  });
  if (problem.errors === undefined) {
    return head;
  }
  const errors = problem.errors
    .entries()
    .map(([field, message]) => `${JSON.stringify(field)}:${JSON.stringify([message])}`)
    .join(',');
  return `${head.slice(0, -1)},"errors":{${errors}}}`;
}

export function sendProblem(reply: FastifyReply, problem: Problem): FastifyReply {
  // A Buffer, not a string: for string payloads Fastify appends "; charset=utf-8" to the content type,
  // but the contract's value is exactly "application/problem+json".
  return reply
    .code(problem.status)
    .header('content-type', PROBLEM_CONTENT_TYPE)
    .send(Buffer.from(serializeProblem(problem), 'utf8'));
}

/** The request path without the query string. */
export function instanceOf(request: FastifyRequest): string {
  const queryStart = request.url.indexOf('?');
  return queryStart === -1 ? request.url : request.url.slice(0, queryStart);
}

function problem(
  request: FastifyRequest,
  status: number,
  type: string,
  title: string,
  detail: string,
  errors?: FieldErrors,
): Problem {
  return {
    status,
    type: TYPE_BASE + type,
    title,
    detail,
    instance: instanceOf(request),
    ...(errors === undefined ? {} : { errors }),
  };
}

/** Every Problem Details response the backend can produce, with the contract's exact wording. */
export const Problems = {
  badRequest: (req: FastifyRequest, errors: FieldErrors) =>
    problem(req, 400, 'bad-request', 'Bad Request', 'The request is malformed.', errors),
  invalidJson: (req: FastifyRequest) =>
    problem(req, 400, 'bad-request', 'Bad Request', 'The request body is not valid JSON.', new FieldErrors()),
  notAnObject: (req: FastifyRequest) =>
    problem(req, 400, 'bad-request', 'Bad Request', 'The request body must be a JSON object.', new FieldErrors()),
  todoItemNotFound: (req: FastifyRequest, id: string) =>
    problem(req, 404, 'not-found', 'Not Found', `Todo item '${id}' was not found.`),
  routeNotFound: (req: FastifyRequest) =>
    problem(req, 404, 'not-found', 'Not Found', 'The requested resource was not found.'),
  methodNotAllowed: (req: FastifyRequest) =>
    problem(req, 405, 'method-not-allowed', 'Method Not Allowed', 'The method is not allowed for this resource.'),
  unsupportedMediaType: (req: FastifyRequest) =>
    problem(req, 415, 'unsupported-media-type', 'Unsupported Media Type', 'The content type is not supported.'),
  validation: (req: FastifyRequest, errors: FieldErrors) =>
    problem(req, 422, 'validation', 'Validation Failed', 'One or more fields are invalid.', errors),
  internal: (req: FastifyRequest) =>
    problem(req, 500, 'internal', 'Internal Server Error', 'An unexpected error occurred.'),
};
