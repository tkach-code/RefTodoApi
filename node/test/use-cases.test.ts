import assert from 'node:assert/strict';
import { beforeEach, describe, test } from 'node:test';
import { createTodoItemUseCases, type TodoItemUseCases } from '../src/application/todo-item-use-cases.ts';
import type { TodoItemDetails } from '../src/domain/todo-item.ts';
import { FakeClock, FakeTodoItemRepository } from './fakes.ts';

const START = new Date('2026-11-30T12:00:00.000Z');
const details = (title = 'Buy milk'): TodoItemDetails => ({
  title,
  description: 'desc',
  priority: 'high',
  isCompleted: false,
  dueDate: Temporal.PlainDate.from('2026-12-24'),
});

describe('todo item use cases', () => {
  let repository: FakeTodoItemRepository;
  let clock: FakeClock;
  let useCases: TodoItemUseCases;

  beforeEach(() => {
    repository = new FakeTodoItemRepository();
    clock = new FakeClock(START);
    useCases = createTodoItemUseCases({ repository, clock });
  });

  test('create generates a UUIDv7 and stores the item', async () => {
    const item = await useCases.create(details());
    assert.match(item.id, /^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
    assert.equal(item.createdAt.getTime(), START.getTime());
    assert.equal(repository.items.size, 1);
  });

  test('list returns newest first with totals', async () => {
    for (let i = 0; i < 5; i++) {
      await useCases.create(details(`Item ${i}`));
      clock.advance(1000);
    }
    const page = await useCases.list(2, 2);
    assert.deepEqual(page.items.map((x) => x.details.title), ['Item 2', 'Item 1']);
    assert.equal(page.totalItems, 5);
    assert.equal(page.totalPages, 3);
  });

  test('list past the last page is empty; no items means zero pages', async () => {
    assert.equal((await useCases.list(1, 20)).totalPages, 0);
    await useCases.create(details());
    const page = await useCases.list(9, 20);
    assert.equal(page.items.length, 0);
    assert.equal(page.totalPages, 1);
  });

  for (const [page, pageSize] of [[0, 20], [1, 0], [1, 101], [1.5, 20]] as const) {
    test(`list rejects page=${page} pageSize=${pageSize}`, async () => {
      await assert.rejects(useCases.list(page, pageSize), RangeError);
    });
  }

  test('replace overwrites every field and keeps createdAt', async () => {
    const item = await useCases.create(details());
    clock.advance(60_000);
    const replaced = await useCases.replace(item.id, {
      title: 'Replaced', description: null, priority: 'medium', isCompleted: false, dueDate: null,
    });
    assert.ok(replaced);
    assert.equal(replaced.details.title, 'Replaced');
    assert.equal(replaced.details.description, null);
    assert.equal(replaced.details.dueDate, null);
    assert.equal(replaced.createdAt.getTime(), START.getTime());
    assert.equal(replaced.updatedAt.getTime(), START.getTime() + 60_000);
  });

  test('replace of an unknown id returns null and creates nothing', async () => {
    assert.equal(await useCases.replace('01a0f67a-3800-7287-b4be-000000000000', details()), null);
    assert.equal(repository.items.size, 0);
  });

  test('patch changes only the fields that are set', async () => {
    const item = await useCases.create(details());
    const patched = await useCases.patch(item.id, { isCompleted: true });
    assert.ok(patched);
    assert.equal(patched.details.isCompleted, true);
    assert.equal(patched.details.title, 'Buy milk');
    assert.equal(patched.details.description, 'desc');
    assert.equal(patched.details.dueDate?.toString(), '2026-12-24');
  });

  test('patch with explicit null clears optional fields', async () => {
    const item = await useCases.create(details());
    const patched = await useCases.patch(item.id, { description: null, dueDate: null });
    assert.ok(patched);
    assert.equal(patched.details.description, null);
    assert.equal(patched.details.dueDate, null);
    assert.equal(patched.details.title, 'Buy milk');
  });

  test('an empty patch still bumps updatedAt', async () => {
    const item = await useCases.create(details());
    clock.advance(3000);
    const patched = await useCases.patch(item.id, {});
    assert.ok(patched);
    assert.equal(patched.updatedAt.getTime(), START.getTime() + 3000);
    assert.equal(patched.createdAt.getTime(), START.getTime());
  });

  test('delete reports whether the item existed', async () => {
    const item = await useCases.create(details());
    assert.equal(await useCases.delete(item.id), true);
    assert.equal(await useCases.delete(item.id), false);
    assert.equal(await useCases.get(item.id), null);
  });
});
