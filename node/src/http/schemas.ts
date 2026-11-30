import * as T from 'typebox';

// TypeBox schemas for the generated OpenAPI document and for fast response serialization.
// They are NOT used to validate requests: Fastify's validator is switched off (see app.ts) because the
// contract needs exact messages, ordering and "left out vs null" handling that JSON Schema errors
// can't express. Requests are checked by guards.ts / todo-item-request.ts instead.

const Nullable = <S extends T.TSchema>(schema: S) => T.Union([schema, T.Null()]);
const Priority = T.Union([T.Literal('low'), T.Literal('medium'), T.Literal('high')]);

export const TodoItemSchema = T.Object(
  {
    id: T.String({ format: 'uuid' }),
    title: T.String({ minLength: 1, maxLength: 200 }),
    description: Nullable(T.String({ maxLength: 2000 })),
    priority: Priority,
    isCompleted: T.Boolean(),
    dueDate: Nullable(T.String({ format: 'date' })),
    createdAt: T.String({ format: 'date-time' }),
    updatedAt: T.String({ format: 'date-time' }),
  },
  { $id: 'TodoItem', additionalProperties: false },
);

export const TodoItemPageSchema = T.Object(
  {
    items: T.Array(T.Ref('TodoItem')),
    page: T.Integer({ minimum: 1 }),
    pageSize: T.Integer({ minimum: 1, maximum: 100 }),
    totalItems: T.Integer({ minimum: 0 }),
    totalPages: T.Integer({ minimum: 0 }),
  },
  { $id: 'TodoItemPage', additionalProperties: false },
);

export const TodoItemWriteSchema = T.Object(
  {
    title: T.String({ minLength: 1, maxLength: 200 }),
    description: T.Optional(Nullable(T.String({ maxLength: 2000 }))),
    priority: T.Optional(Priority),
    isCompleted: T.Optional(T.Boolean()),
    dueDate: T.Optional(Nullable(T.String({ format: 'date' }))),
  },
  { additionalProperties: false, description: 'Body for create (POST) and replace (PUT).' },
);

export const TodoItemPatchSchema = T.Partial(TodoItemWriteSchema, {
  additionalProperties: false,
  description: 'JSON Merge Patch: every field optional; null clears description and dueDate.',
});

export const ProblemSchema = T.Object(
  {
    type: T.String({ format: 'uri' }),
    title: T.String(),
    status: T.Integer(),
    detail: T.String(),
    instance: T.String(),
    errors: T.Optional(T.Record(T.String(), T.Array(T.String()))),
  },
  { $id: 'Problem', description: 'RFC 9457 Problem Details' },
);

export const IdParamsSchema = T.Object({ id: T.String({ description: 'UUID (canonical 8-4-4-4-12 form)' }) });

export const PagingQuerySchema = T.Object({
  page: T.Optional(T.Integer({ minimum: 1, maximum: 2147483647, default: 1 })),
  pageSize: T.Optional(T.Integer({ minimum: 1, maximum: 100, default: 20 })),
});

/** Problem responses for the given status codes (documentation only: problems are sent as strings). */
export function problemResponses(...codes: number[]): Record<number, { $ref: string }> {
  return Object.fromEntries(codes.map((code) => [code, { $ref: 'Problem#' }]));
}
