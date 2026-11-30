import type { PagedResult, TodoItemPatch } from '../application/todo-item-use-cases.ts';
import { DEFAULT_PRIORITY, type Priority } from '../domain/priority.ts';
import type { TodoItem, TodoItemDetails } from '../domain/todo-item.ts';
import { parseDate, type TodoItemRequest } from './todo-item-request.ts';

/** Response DTO: the wire shape of a todo item. */
export interface TodoItemResponse {
  id: string;
  title: string;
  description: string | null;
  priority: Priority;
  isCompleted: boolean;
  dueDate: string | null;
  createdAt: string;
  updatedAt: string;
}

export interface TodoItemPageResponse {
  items: TodoItemResponse[];
  page: number;
  pageSize: number;
  totalItems: number;
  totalPages: number;
}

export function toResponse(item: TodoItem): TodoItemResponse {
  const { details } = item;
  return {
    id: item.id,
    title: details.title,
    description: details.description,
    priority: details.priority,
    isCompleted: details.isCompleted,
    dueDate: details.dueDate?.toString() ?? null,
    // toISOString() is exactly the contract's format: UTC, 3 decimal places, 'Z'.
    createdAt: item.createdAt.toISOString(),
    updatedAt: item.updatedAt.toISOString(),
  };
}

export function toPageResponse(page: PagedResult<TodoItem>): TodoItemPageResponse {
  return {
    items: page.items.map(toResponse),
    page: page.page,
    pageSize: page.pageSize,
    totalItems: page.totalItems,
    totalPages: page.totalPages,
  };
}

/** A validated create/replace body. Left-out fields take their defaults. */
export function toDetails(request: TodoItemRequest): TodoItemDetails {
  return {
    title: request.title!,
    description: request.description ?? null,
    priority: (request.priority as Priority | undefined) ?? DEFAULT_PRIORITY,
    isCompleted: request.isCompleted ?? false,
    dueDate: typeof request.dueDate === 'string' ? parseDate(request.dueDate) : null,
  };
}

/** A validated merge-patch body. Left-out fields stay left out. */
export function toPatch(request: TodoItemRequest): TodoItemPatch {
  return {
    ...(request.title !== undefined && { title: request.title }),
    ...(request.description !== undefined && { description: request.description }),
    ...(request.priority !== undefined && { priority: request.priority as Priority }),
    ...(request.isCompleted !== undefined && { isCompleted: request.isCompleted }),
    ...(request.dueDate !== undefined && {
      dueDate: request.dueDate === null ? null : parseDate(request.dueDate),
    }),
  };
}
