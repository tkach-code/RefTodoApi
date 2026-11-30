import { isPriority } from '../domain/priority.ts';
import { DESCRIPTION_MAX_LENGTH, TITLE_MAX_LENGTH } from '../domain/todo-item.ts';
import { textLength, trimText } from '../domain/todo-text.ts';
import type { FieldErrors } from './problems.ts';
import { Messages } from './validation-messages.ts';

/**
 * A request body after its JSON shape has been checked. An absent key means "left out"; a present key
 * holds a value of the right JSON type (null only where the contract allows it).
 */
export interface TodoItemRequest {
  title?: string;
  description?: string | null;
  priority?: string;
  isCompleted?: boolean;
  dueDate?: string | null;
}

const READ_ONLY_FIELDS = new Set(['id', 'createdAt', 'updatedAt']);

/**
 * Phase 1: JSON shape (unknown and read-only fields, nulls, JSON types, required title). A field that
 * fails here is left out of the result, so phase 2 does not report it a second time.
 */
export function readTodoItemRequest(
  body: Record<string, unknown>,
  titleRequired: boolean,
  errors: FieldErrors,
): TodoItemRequest {
  const request: TodoItemRequest = {};

  for (const [field, value] of Object.entries(body)) {
    switch (field) {
      case 'title':
        if (value === null) errors.add(field, Messages.notNull);
        else if (typeof value === 'string') request.title = value;
        else errors.add(field, Messages.mustBeString);
        break;
      case 'description':
        if (value === null || typeof value === 'string') request.description = value;
        else errors.add(field, Messages.mustBeString);
        break;
      case 'priority':
        if (value === null) errors.add(field, Messages.notNull);
        else if (typeof value === 'string') request.priority = value;
        else errors.add(field, Messages.priorityInvalid);
        break;
      case 'isCompleted':
        if (value === null) errors.add(field, Messages.notNull);
        else if (typeof value === 'boolean') request.isCompleted = value;
        else errors.add(field, Messages.mustBeBoolean);
        break;
      case 'dueDate':
        if (value === null || typeof value === 'string') request.dueDate = value;
        else errors.add(field, Messages.dateInvalid);
        break;
      default:
        errors.add(field, READ_ONLY_FIELDS.has(field) ? Messages.readOnly : Messages.unknownField);
    }
  }

  if (titleRequired && !Object.hasOwn(body, 'title')) {
    errors.add('title', Messages.required);
  }
  return request;
}

/** Phase 2: value rules for fields whose shape phase 1 accepted. One message per field. */
export function validateTodoItemRequest(request: TodoItemRequest, errors: FieldErrors): void {
  if (request.title !== undefined) {
    const title = trimText(request.title);
    if (title.length === 0) errors.add('title', Messages.notEmpty);
    else if (textLength(title) > TITLE_MAX_LENGTH) errors.add('title', Messages.titleTooLong);
  }
  if (typeof request.description === 'string' && textLength(request.description) > DESCRIPTION_MAX_LENGTH) {
    errors.add('description', Messages.descriptionTooLong);
  }
  if (request.priority !== undefined && !isPriority(request.priority)) {
    errors.add('priority', Messages.priorityInvalid);
  }
  if (typeof request.dueDate === 'string' && parseDate(request.dueDate) === null) {
    errors.add('dueDate', Messages.dateInvalid);
  }
}

/** Strictly YYYY-MM-DD: zero-padded, no time part, a real calendar date. */
export function parseDate(value: string): Temporal.PlainDate | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) {
    return null;
  }
  try {
    // overflow: 'reject' turns 2026-02-30 into an error instead of clamping it to 2026-02-28.
    const [year, month, day] = value.split('-').map(Number) as [number, number, number];
    return Temporal.PlainDate.from({ year, month, day }, { overflow: 'reject' });
  } catch {
    return null;
  }
}
