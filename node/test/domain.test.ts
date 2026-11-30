import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import { DomainValidationError, TodoItem, type TodoItemDetails } from '../src/domain/todo-item.ts';
import { textLength, trimText } from '../src/domain/todo-text.ts';

const NOW = new Date('2026-11-30T12:00:00.123Z');
const details = (overrides: Partial<TodoItemDetails> = {}): TodoItemDetails => ({
  title: 'Buy milk',
  description: null,
  priority: 'medium',
  isCompleted: false,
  dueDate: null,
  ...overrides,
});

describe('todo text', () => {
  test('trims Unicode White_Space, but not U+FEFF (which String.prototype.trim removes)', () => {
    assert.equal(trimText('   Buy milk \t\n'), 'Buy milk');
    assert.equal(trimText('﻿BOM'), '﻿BOM');
    assert.equal('﻿BOM'.trim(), 'BOM');
  });

  test('counts code points, not UTF-16 units', () => {
    const emoji = '😀'.repeat(200);
    assert.equal(emoji.length, 400);
    assert.equal(textLength(emoji), 200);
  });
});

describe('TodoItem', () => {
  test('create trims the title and keeps the description as given', () => {
    const item = TodoItem.create('id-1', details({ title: '  Buy milk  ', description: '  spaced  ' }), NOW);
    assert.equal(item.details.title, 'Buy milk');
    assert.equal(item.details.description, '  spaced  ');
  });

  test('create sets both timestamps to now, without sharing the Date instance', () => {
    const now = new Date(NOW);
    const item = TodoItem.create('id-1', details(), now);
    now.setFullYear(2000);
    assert.equal(item.createdAt.toISOString(), '2026-11-30T12:00:00.123Z');
    assert.equal(item.updatedAt.toISOString(), '2026-11-30T12:00:00.123Z');
  });

  for (const title of ['', '   ', '  ']) {
    test(`create rejects a title that is empty after trimming: ${JSON.stringify(title)}`, () => {
      assert.throws(() => TodoItem.create('id-1', details({ title }), NOW), DomainValidationError);
    });
  }

  test('title limit is 200 code points', () => {
    TodoItem.create('id-1', details({ title: '😀'.repeat(200) }), NOW);
    assert.throws(() => TodoItem.create('id-1', details({ title: '😀'.repeat(201) }), NOW), DomainValidationError);
  });

  test('description limit is 2000 code points', () => {
    assert.throws(
      () => TodoItem.create('id-1', details({ description: 'd'.repeat(2001) }), NOW),
      DomainValidationError,
    );
  });

  test('update replaces fields and bumps only updatedAt', () => {
    const item = TodoItem.create('id-1', details(), NOW);
    const later = new Date(NOW.getTime() + 60_000);
    const dueDate = Temporal.PlainDate.from('2027-01-01');

    item.update(details({ title: ' New ', priority: 'high', isCompleted: true, dueDate }), later);

    assert.equal(item.details.title, 'New');
    assert.equal(item.details.priority, 'high');
    assert.equal(item.details.isCompleted, true);
    assert.ok(item.details.dueDate?.equals(dueDate));
    assert.equal(item.createdAt.getTime(), NOW.getTime());
    assert.equal(item.updatedAt.getTime(), later.getTime());
  });

  test('update with invalid details changes nothing', () => {
    const item = TodoItem.create('id-1', details(), NOW);
    assert.throws(() => item.update(details({ title: '' }), new Date()), DomainValidationError);
    assert.equal(item.details.title, 'Buy milk');
    assert.equal(item.updatedAt.getTime(), NOW.getTime());
  });
});
