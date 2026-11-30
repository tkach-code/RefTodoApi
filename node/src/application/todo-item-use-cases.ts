import { randomUUIDv7 } from 'node:crypto';
import type { Priority } from '../domain/priority.ts';
import { TodoItem, type TodoItemDetails } from '../domain/todo-item.ts';
import type { Clock, IdGenerator, TodoItemRepository } from './ports.ts';

export const MAX_PAGE_SIZE = 100;

/**
 * A partial update. With `exactOptionalPropertyTypes` a key is either absent (no change) or holds a
 * value, and `null` clears the optional fields: the three states JSON Merge Patch needs, for free.
 */
export interface TodoItemPatch {
  readonly title?: string;
  readonly description?: string | null;
  readonly priority?: Priority;
  readonly isCompleted?: boolean;
  readonly dueDate?: Temporal.PlainDate | null;
}

export interface PagedResult<T> {
  readonly items: readonly T[];
  readonly page: number;
  readonly pageSize: number;
  readonly totalItems: number;
  /** ceil(totalItems / pageSize); 0 when there are no items. */
  readonly totalPages: number;
}

export function applyPatch(current: TodoItemDetails, patch: TodoItemPatch): TodoItemDetails {
  return {
    title: patch.title ?? current.title,
    description: patch.description !== undefined ? patch.description : current.description,
    priority: patch.priority ?? current.priority,
    isCompleted: patch.isCompleted ?? current.isCompleted,
    dueDate: patch.dueDate !== undefined ? patch.dueDate : current.dueDate,
  };
}

export interface TodoItemUseCases {
  list(page: number, pageSize: number): Promise<PagedResult<TodoItem>>;
  get(id: string): Promise<TodoItem | null>;
  create(details: TodoItemDetails): Promise<TodoItem>;
  /** Never creates: `null` when there is no such item. */
  replace(id: string, details: TodoItemDetails): Promise<TodoItem | null>;
  /** Changes only the fields the patch sets; an empty patch still bumps updatedAt. */
  patch(id: string, patch: TodoItemPatch): Promise<TodoItem | null>;
  delete(id: string): Promise<boolean>;
}

export function createTodoItemUseCases(deps: {
  repository: TodoItemRepository;
  clock?: Clock;
  newId?: IdGenerator;
}): TodoItemUseCases {
  const { repository } = deps;
  const clock = deps.clock ?? { now: () => new Date() };
  const newId = deps.newId ?? randomUUIDv7;

  async function modify(id: string, change: (item: TodoItem) => TodoItemDetails): Promise<TodoItem | null> {
    const item = await repository.get(id);
    if (item === null) {
      return null;
    }
    item.update(change(item), clock.now());
    await repository.update(item);
    return item;
  }

  return {
    async list(page, pageSize) {
      if (!Number.isInteger(page) || page < 1) throw new RangeError('page must be >= 1');
      if (!Number.isInteger(pageSize) || pageSize < 1 || pageSize > MAX_PAGE_SIZE) {
        throw new RangeError(`pageSize must be between 1 and ${MAX_PAGE_SIZE}`);
      }
      const { items, totalItems } = await repository.list((page - 1) * pageSize, pageSize);
      return { items, page, pageSize, totalItems, totalPages: Math.ceil(totalItems / pageSize) };
    },

    get: (id) => repository.get(id),

    async create(details) {
      const item = TodoItem.create(newId(), details, clock.now());
      await repository.add(item);
      return item;
    },

    replace: (id, details) => modify(id, () => details),

    patch: (id, patch) => modify(id, (item) => applyPatch(item.details, patch)),

    delete: (id) => repository.delete(id),
  };
}
