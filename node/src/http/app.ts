import { randomUUID } from 'node:crypto';
import swagger from '@fastify/swagger';
import Fastify, { LogController, type FastifyInstance, type FastifyServerOptions } from 'fastify';
import type { HealthProbe } from '../application/ports.ts';
import type { TodoItemUseCases } from '../application/todo-item-use-cases.ts';
import { FieldErrors, instanceOf, Problems, sendProblem } from './problems.ts';
import { ProblemSchema, TodoItemPageSchema, TodoItemSchema } from './schemas.ts';
import { todoItemRoutes } from './todo-item-routes.ts';

export const BACKEND_NAME = 'node';

export interface AppDependencies {
  useCases: TodoItemUseCases;
  healthProbe: HealthProbe;
  logger?: FastifyServerOptions['logger'];
}

export async function buildApp(deps: AppDependencies): Promise<FastifyInstance> {
  const app = Fastify({
    logger: deps.logger ?? false,
    // Echo the caller's X-Request-Id (Kong sets one); otherwise generate a UUID.
    requestIdHeader: 'x-request-id',
    genReqId: () => randomUUID(),
    // Fastify's own two lines per request are replaced by one access line in onResponse below.
    logController: new LogController({ disableRequestLogging: true, requestIdLogLabel: 'requestId' }),
  });

  // Requests are validated by hand (guards.ts) to produce the contract's exact errors in the contract's
  // order; schemas stay for OpenAPI and response serialization only.
  app.setValidatorCompiler(() => () => true);

  // Keep every body as a raw string. Fastify's built-in JSON parser would reject a bad content type
  // (415) or bad JSON (400) before the route runs, which breaks the order of checks: a malformed id
  // must win (400) over both.
  app.removeAllContentTypeParsers();
  app.addContentTypeParser('*', { parseAs: 'string' }, (_request, body, done) => done(null, body));

  app.addHook('onSend', async (request, reply, payload) => {
    reply.header('x-backend', BACKEND_NAME);
    reply.header('x-request-id', request.id);
    return payload;
  });

  app.addHook('onResponse', async (request, reply) => {
    request.log.info(
      { method: request.method, path: instanceOf(request), statusCode: reply.statusCode, elapsedMs: reply.elapsedTime },
      'request completed',
    );
  });

  app.setNotFoundHandler((request, reply) => sendProblem(reply, Problems.routeNotFound(request)));

  app.setErrorHandler((error, request, reply) => {
    // Framework errors with a 4xx status (e.g. body too large, broken Content-Length) are client errors.
    const status = (error as { statusCode?: number }).statusCode ?? 500;
    if (status >= 400 && status < 500) {
      return sendProblem(reply, Problems.badRequest(request, new FieldErrors()));
    }
    request.log.error({ err: error }, 'unhandled error');
    return sendProblem(reply, Problems.internal(request));
  });

  app.addSchema(TodoItemSchema);
  app.addSchema(TodoItemPageSchema);
  app.addSchema(ProblemSchema);

  await app.register(swagger, {
    openapi: {
      openapi: '3.1.0',
      info: { title: 'Todo API (node backend)', version: '1.0.0' },
    },
  });

  app.get('/openapi.json', { schema: { hide: true } }, async () => app.swagger());

  app.get('/health', { schema: { hide: true } }, async (_request, reply) => {
    const healthy = await deps.healthProbe.isHealthy();
    return reply.code(healthy ? 200 : 503).send({ status: healthy ? 'ok' : 'unavailable' });
  });

  await app.register(todoItemRoutes, { prefix: '/api/v1/todos', useCases: deps.useCases });

  return app;
}
