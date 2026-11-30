import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import { compareCodePoints, FieldErrors, serializeProblem } from '../src/http/problems.ts';
import { parseDate } from '../src/http/todo-item-request.ts';

describe('problem serialization', () => {
  test('orders errors by code point, including integer-like and astral keys', () => {
    const errors = new FieldErrors();
    for (const key of ['title', '9', '😀', 'Zeta', '10', '～']) errors.add(key, 'x');

    const body = serializeProblem({
      status: 422, type: 't', title: 'T', detail: 'd', instance: '/i', errors,
    });

    // A plain JS object would put "9" before "10" and the emoji before "～".
    assert.equal(
      body,
      '{"type":"t","title":"T","status":422,"detail":"d","instance":"/i",' +
        '"errors":{"10":["x"],"9":["x"],"Zeta":["x"],"title":["x"],"～":["x"],"😀":["x"]}}',
    );
  });

  test('keeps the first message per field', () => {
    const errors = new FieldErrors();
    errors.add('title', 'first');
    errors.add('title', 'second');
    assert.deepEqual(errors.entries(), [['title', 'first']]);
  });

  test('compareCodePoints differs from the default UTF-16 sort for astral characters', () => {
    assert.deepEqual(['😀', '～'].sort(), ['😀', '～']);
    assert.deepEqual(['😀', '～'].sort(compareCodePoints), ['～', '😀']);
  });
});

describe('parseDate', () => {
  test('accepts real YYYY-MM-DD dates', () => {
    assert.equal(parseDate('2028-02-29')?.toString(), '2028-02-29');
  });

  for (const value of ['2026-02-30', '2026-13-01', '31-12-2026', '2026-1-5', '2026-12-31T00:00:00Z', ' 2026-12-31']) {
    test(`rejects ${JSON.stringify(value)}`, () => {
      assert.equal(parseDate(value), null);
    });
  }
});
