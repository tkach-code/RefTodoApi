import { Kysely, PostgresDialect, type ColumnType } from 'kysely';
import pg from 'pg';

/** Row model for the `todo_items` table (schema owned by db/init, see ADR-0003). */
export interface TodoItemsTable {
  id: string;
  title: string;
  description: string | null;
  priority: 'low' | 'medium' | 'high';
  is_completed: boolean;
  /** 'YYYY-MM-DD' text: see the `date` type parser below. */
  due_date: string | null;
  created_at: ColumnType<Date, Date, never>;
  updated_at: Date;
}

export interface Database {
  todo_items: TodoItemsTable;
}

const DATE_OID = 1082;

/**
 * pg parses a `date` column into a JS Date at *local* midnight, which shifts the day in any time zone
 * west of UTC. Keep it as the 'YYYY-MM-DD' text Postgres sends; the repository turns it into a
 * Temporal.PlainDate.
 */
type ValueParser = (value: string) => unknown;
const keepText: ValueParser = (value) => value;
const types = {
  getTypeParser: ((oid: number, format?: 'text' | 'binary'): ValueParser =>
    oid === DATE_OID ? keepText : (pg.types.getTypeParser(oid, format) as ValueParser)) as typeof pg.types.getTypeParser,
};

/**
 * DATABASE_URL is a postgres:// URL, which pg accepts as-is.
 *
 * `onIdleClientError` is required, not optional: when Postgres closes an idle pooled connection (restart,
 * failover, admin command) the pool emits 'error', and an 'error' event without a listener crashes the
 * whole Node process. With a listener the pool just drops that connection and reconnects on demand.
 */
export function createDatabase(databaseUrl: string, onIdleClientError: (error: Error) => void): Kysely<Database> {
  const pool = new pg.Pool({ connectionString: databaseUrl, types, max: 10 });
  pool.on('error', onIdleClientError);
  return new Kysely<Database>({ dialect: new PostgresDialect({ pool }) });
}
