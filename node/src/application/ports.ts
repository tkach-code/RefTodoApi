import type { TodoItem } from '../domain/todo-item.ts';

/** Storage for todo items. Implemented by the infrastructure layer. */
export interface TodoItemRepository {
  /** Items ordered newest first (createdAt desc, then id desc), plus the total count. */
  list(offset: number, limit: number): Promise<{ items: TodoItem[]; totalItems: number }>;
  get(id: string): Promise<TodoItem | null>;
  add(item: TodoItem): Promise<void>;
  update(item: TodoItem): Promise<void>;
  /** @returns false when no item had that id. */
  delete(id: string): Promise<boolean>;
}

/** Whether the storage behind the application is reachable. */
export interface HealthProbe {
  isHealthy(): Promise<boolean>;
}

/** Current time; injected so tests control it. */
export interface Clock {
  now(): Date;
}

/** Generates ids for new todo items (UUIDv7). */
export type IdGenerator = () => string;
