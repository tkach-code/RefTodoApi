import { type Priority, isPriority } from './priority.ts';
import { textLength, trimText } from './todo-text.ts';

export const TITLE_MAX_LENGTH = 200;
export const DESCRIPTION_MAX_LENGTH = 2000;

/** A domain rule was broken. The HTTP layer validates first, so reaching this is a bug. */
export class DomainValidationError extends Error {
  override name = 'DomainValidationError';
}

/** The fields of a todo item a consumer controls (everything except id and timestamps). */
export interface TodoItemDetails {
  readonly title: string;
  readonly description: string | null;
  readonly priority: Priority;
  readonly isCompleted: boolean;
  readonly dueDate: Temporal.PlainDate | null;
}

/** A single task a consumer wants to track. */
export class TodoItem {
  readonly id: string;
  readonly createdAt: Date;
  #details: TodoItemDetails;
  #updatedAt: Date;

  private constructor(id: string, details: TodoItemDetails, createdAt: Date, updatedAt: Date) {
    this.id = id;
    this.#details = details;
    this.createdAt = createdAt;
    this.#updatedAt = updatedAt;
  }

  /** Creates a new todo item. Both timestamps are `now`. */
  static create(id: string, details: TodoItemDetails, now: Date): TodoItem {
    const timestamp = toStoredTimestamp(now);
    return new TodoItem(id, normalize(details), timestamp, timestamp);
  }

  /** Rebuilds a todo item that was already stored. No rules are re-applied. */
  static restore(id: string, details: TodoItemDetails, createdAt: Date, updatedAt: Date): TodoItem {
    return new TodoItem(id, details, createdAt, updatedAt);
  }

  get details(): TodoItemDetails {
    return this.#details;
  }

  get updatedAt(): Date {
    return this.#updatedAt;
  }

  /** Replaces every consumer-controlled field and bumps `updatedAt`. Nothing changes if a rule fails. */
  update(details: TodoItemDetails, now: Date): void {
    this.#details = normalize(details);
    this.#updatedAt = toStoredTimestamp(now);
  }
}

/**
 * The contract exposes milliseconds only. A JS Date already has millisecond precision, so this
 * only copies the value; it exists to make the rule explicit and keep callers' Dates unshared.
 */
export function toStoredTimestamp(value: Date): Date {
  return new Date(value.getTime());
}

function normalize(details: TodoItemDetails): TodoItemDetails {
  const title = trimText(details.title);
  if (title.length === 0) {
    throw new DomainValidationError('Title must not be empty.');
  }
  if (textLength(title) > TITLE_MAX_LENGTH) {
    throw new DomainValidationError(`Title must be at most ${TITLE_MAX_LENGTH} characters.`);
  }
  if (details.description !== null && textLength(details.description) > DESCRIPTION_MAX_LENGTH) {
    throw new DomainValidationError(`Description must be at most ${DESCRIPTION_MAX_LENGTH} characters.`);
  }
  if (!isPriority(details.priority)) {
    throw new DomainValidationError(`Unknown priority '${String(details.priority)}'.`);
  }
  return { ...details, title };
}
