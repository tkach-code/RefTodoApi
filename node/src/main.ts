import { createTodoItemUseCases } from './application/todo-item-use-cases.ts';
import { createDatabase } from './infrastructure/database.ts';
import {
  createDatabaseHealthProbe,
  createKyselyTodoItemRepository,
} from './infrastructure/kysely-todo-item-repository.ts';
import { buildApp } from './http/app.ts';

// Composition root: configuration from the environment, then wire the layers together.
const databaseUrl = process.env['DATABASE_URL'];
if (!databaseUrl) {
  throw new Error('DATABASE_URL is not set, e.g. postgres://todo:todo@localhost:5432/todo');
}
const port = Number(process.env['PORT'] ?? 8080);

const db = createDatabase(databaseUrl, (error) => {
  app.log.warn({ err: error }, 'idle database connection closed by the server');
});
const app = await buildApp({
  useCases: createTodoItemUseCases({ repository: createKyselyTodoItemRepository(db) }),
  healthProbe: createDatabaseHealthProbe(db),
  logger: {
    level: process.env['LOG_LEVEL'] ?? 'info',
    timestamp: () => `,"time":"${new Date().toISOString()}"`,
  },
});

// Graceful shutdown: stop accepting requests, finish in-flight ones, then close the pool.
for (const signal of ['SIGINT', 'SIGTERM'] as const) {
  process.once(signal, () => {
    app.log.info({ signal }, 'shutting down');
    void app.close().then(() => db.destroy()).then(() => process.exit(0));
  });
}

await app.listen({ host: '0.0.0.0', port });
