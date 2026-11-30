import type { FastifyInstance, FastifyReply, FastifyRequest } from 'fastify';
import type { TodoItemUseCases } from '../application/todo-item-use-cases.ts';
import { parseId, parsePaging, readBody } from './guards.ts';
import { toDetails, toPageResponse, toPatch, toResponse } from './mapping.ts';
import { Problems, sendProblem } from './problems.ts';
import {
  IdParamsSchema,
  PagingQuerySchema,
  TodoItemPatchSchema,
  TodoItemWriteSchema,
  problemResponses,
} from './schemas.ts';

const TAGS = ['Todo items'];
type IdRequest = FastifyRequest<{ Params: { id: string } }>;

/**
 * Routes for /api/v1/todos. `:id` is any string so a malformed id reaches parseId (400, not 404).
 * `prefixTrailingSlash: 'no-slash'`: by default a '/' route under a prefix also answers the prefix plus
 * a trailing slash; the contract treats "/api/v1/todos/" as an unknown route.
 */
export async function todoItemRoutes(app: FastifyInstance, opts: { useCases: TodoItemUseCases }): Promise<void> {
  const { useCases } = opts;

  app.get('/', {
    prefixTrailingSlash: 'no-slash',
    schema: {
      operationId: 'listTodoItems', summary: 'List todo items, one page at a time', tags: TAGS,
      querystring: PagingQuerySchema,
      response: { 200: { $ref: 'TodoItemPage#' }, ...problemResponses(400) },
    },
  }, async (request, reply) => {
    const paging = parsePaging(request);
    if (!paging.ok) return sendProblem(reply, paging.problem);
    const page = await useCases.list(paging.value.page, paging.value.pageSize);
    return reply.send(toPageResponse(page));
  });

  app.post('/', {
    prefixTrailingSlash: 'no-slash',
    schema: {
      operationId: 'createTodoItem', summary: 'Create a todo item', tags: TAGS,
      body: TodoItemWriteSchema,
      response: { 201: { $ref: 'TodoItem#' }, ...problemResponses(400, 415, 422) },
    },
  }, async (request, reply) => {
    const body = readBody(request, { titleRequired: true, allowMergePatch: false });
    if (!body.ok) return sendProblem(reply, body.problem);
    const item = await useCases.create(toDetails(body.value));
    return reply.code(201).header('location', `/api/v1/todos/${item.id}`).send(toResponse(item));
  });

  app.get('/:id', {
    schema: {
      operationId: 'getTodoItem', summary: 'Get one todo item', tags: TAGS, params: IdParamsSchema,
      response: { 200: { $ref: 'TodoItem#' }, ...problemResponses(400, 404) },
    },
  }, async (request: IdRequest, reply) => {
    const id = parseId(request, request.params.id);
    if (!id.ok) return sendProblem(reply, id.problem);
    const item = await useCases.get(id.value);
    return item === null ? sendProblem(reply, Problems.todoItemNotFound(request, id.value)) : reply.send(toResponse(item));
  });

  app.put('/:id', {
    schema: {
      operationId: 'replaceTodoItem', summary: 'Replace a todo item', tags: TAGS, params: IdParamsSchema,
      body: TodoItemWriteSchema,
      response: { 200: { $ref: 'TodoItem#' }, ...problemResponses(400, 404, 415, 422) },
    },
  }, async (request: IdRequest, reply) => {
    const id = parseId(request, request.params.id);
    if (!id.ok) return sendProblem(reply, id.problem);
    const body = readBody(request, { titleRequired: true, allowMergePatch: false });
    if (!body.ok) return sendProblem(reply, body.problem);
    const item = await useCases.replace(id.value, toDetails(body.value));
    return item === null ? sendProblem(reply, Problems.todoItemNotFound(request, id.value)) : reply.send(toResponse(item));
  });

  app.patch('/:id', {
    schema: {
      operationId: 'patchTodoItem', summary: 'Partially update a todo item (JSON Merge Patch)', tags: TAGS,
      params: IdParamsSchema,
      body: TodoItemPatchSchema,
      consumes: ['application/merge-patch+json', 'application/json'],
      response: { 200: { $ref: 'TodoItem#' }, ...problemResponses(400, 404, 415, 422) },
    },
  }, async (request: IdRequest, reply) => {
    const id = parseId(request, request.params.id);
    if (!id.ok) return sendProblem(reply, id.problem);
    const body = readBody(request, { titleRequired: false, allowMergePatch: true });
    if (!body.ok) return sendProblem(reply, body.problem);
    const item = await useCases.patch(id.value, toPatch(body.value));
    return item === null ? sendProblem(reply, Problems.todoItemNotFound(request, id.value)) : reply.send(toResponse(item));
  });

  app.delete('/:id', {
    schema: {
      operationId: 'deleteTodoItem', summary: 'Delete a todo item', tags: TAGS, params: IdParamsSchema,
      response: { 204: { type: 'null', description: 'Deleted' }, ...problemResponses(400, 404) },
    },
  }, async (request: IdRequest, reply) => {
    const id = parseId(request, request.params.id);
    if (!id.ok) return sendProblem(reply, id.problem);
    return (await useCases.delete(id.value))
      ? reply.code(204).send()
      : sendProblem(reply, Problems.todoItemNotFound(request, id.value));
  });

  // Fastify answers an unrouted method with 404; the contract wants 405 plus an Allow header.
  const methodNotAllowed = (allow: string) => (request: FastifyRequest, reply: FastifyReply) =>
    sendProblem(reply.header('allow', allow), Problems.methodNotAllowed(request));
  const hidden = { schema: { hide: true } };
  app.route({ method: ['PUT', 'PATCH', 'DELETE'], url: '/', prefixTrailingSlash: 'no-slash', ...hidden, handler: methodNotAllowed('GET, POST') });
  app.route({ method: ['POST'], url: '/:id', ...hidden, handler: methodNotAllowed('DELETE, GET, PATCH, PUT') });
}
