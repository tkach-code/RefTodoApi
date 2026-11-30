import type { Clock, TodoItemRepository } from '../src/application/ports.ts';
import type { TodoItem } from '../src/domain/todo-item.ts';

/** A clock that only moves when told to. */
export class FakeClock implements Clock {
  #now: Date;

  constructor(start: Date) {
    this.#now = start;
  }

  now(): Date {
    return new Date(this.#now);
  }

  advance(ms: number): void {
    this.#now = new Date(this.#now.getTime() + ms);
  }
}

/** In-memory repository with the same ordering rules as the real one. */
export class FakeTodoItemRepository implements TodoItemRepository {
  readonly items = new Map<string, TodoItem>();

  async list(offset: number, limit: number): Promise<{ items: TodoItem[]; totalItems: number }> {
    const sorted = [...this.items.values()].sort(
      (a, b) => b.createdAt.getTime() - a.createdAt.getTime() || (a.id < b.id ? 1 : a.id > b.id ? -1 : 0),
    );
    return { items: sorted.slice(offset, offset + limit), totalItems: sorted.length };
  }

  async get(id: string): Promise<TodoItem | null> {
    return this.items.get(id) ?? null;
  }

  async add(item: TodoItem): Promise<void> {
    this.items.set(item.id, item);
  }

  async update(item: TodoItem): Promise<void> {
    this.items.set(item.id, item);
  }

  async delete(id: string): Promise<boolean> {
    return this.items.delete(id);
  }
}
