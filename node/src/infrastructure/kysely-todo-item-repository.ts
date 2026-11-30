import { sql, type Kysely, type Selectable } from 'kysely';
import type { HealthProbe, TodoItemRepository } from '../application/ports.ts';
import { TodoItem } from '../domain/todo-item.ts';
import type { Database, TodoItemsTable } from './database.ts';

type TodoItemRow = Selectable<TodoItemsTable>;

function toDomain(row: TodoItemRow): TodoItem {
  return TodoItem.restore(
    row.id,
    {
      title: row.title,
      description: row.description,
      priority: row.priority,
      isCompleted: row.is_completed,
      dueDate: row.due_date === null ? null : Temporal.PlainDate.from(row.due_date),
    },
    row.created_at,
    row.updated_at,
  );
}

function toRow(item: TodoItem): Omit<TodoItemRow, 'created_at'> {
  const { details } = item;
  return {
    id: item.id,
    title: details.title,
    description: details.description,
    priority: details.priority,
    is_completed: details.isCompleted,
    due_date: details.dueDate?.toString() ?? null,
    updated_at: item.updatedAt,
  };
}

export function createKyselyTodoItemRepository(db: Kysely<Database>): TodoItemRepository {
  return {
    async list(offset, limit) {
      const { count } = await db
        .selectFrom('todo_items')
        .select((eb) => eb.fn.countAll<string>().as('count'))
        .executeTakeFirstOrThrow();
      const totalItems = Number(count);
      if (offset >= totalItems) {
        return { items: [], totalItems };
      }
      const rows = await db
        .selectFrom('todo_items')
        .selectAll()
        .orderBy('created_at', 'desc')
        .orderBy('id', 'desc')
        .offset(offset)
        .limit(limit)
        .execute();
      return { items: rows.map(toDomain), totalItems };
    },

    async get(id) {
      const row = await db.selectFrom('todo_items').selectAll().where('id', '=', id).executeTakeFirst();
      return row === undefined ? null : toDomain(row);
    },

    async add(item) {
      await db
        .insertInto('todo_items')
        .values({ ...toRow(item), created_at: item.createdAt })
        .execute();
    },

    async update(item) {
      const { id, ...changes } = toRow(item);
      await db.updateTable('todo_items').set(changes).where('id', '=', id).execute();
    },

    async delete(id) {
      const result = await db.deleteFrom('todo_items').where('id', '=', id).executeTakeFirst();
      return result.numDeletedRows > 0n;
    },
  };
}

export function createDatabaseHealthProbe(db: Kysely<Database>): HealthProbe {
  return {
    async isHealthy() {
      try {
        await sql`select 1`.execute(db);
        return true;
      } catch {
        return false;
      }
    },
  };
}
