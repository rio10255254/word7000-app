import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import { pathToFileURL } from 'node:url';

// Optional local PostgreSQL-compatible test runtime, kept outside app dependencies.
const runtime = process.argv[2];
if (!runtime) throw new Error('Pass the path to @electric-sql/pglite/dist/index.js');
const { PGlite } = await import(pathToFileURL(runtime).href);
const db = new PGlite();
const migration = (name) => fs.readFile(`supabase/migrations/${name}.sql`, 'utf8');
try {
  await db.exec(`
    create role anon; create role authenticated; create role service_role;
    create schema auth;
    create function auth.jwt() returns jsonb language sql stable as $$ select nullif(current_setting('request.jwt', true), '')::jsonb $$;
    grant usage on schema auth to public;
    create table public.profiles (id text primary key, progress jsonb);
    create table public.live_activity_devices (
      user_id text not null, device_id text not null, push_to_start_token text not null, activity_push_token text,
      enabled boolean not null default true, time_zone text not null default 'UTC', streak integer not null default 0,
      streak_expires_at timestamptz, activity_started_for_expires_at timestamptz,
      daily_target integer not null default 20, studied_today integer not null default 0,
      progress_date date, noon_activity_started_for_local_date date,
      noon_activity_expires_at timestamptz, last_push_error text,
      updated_at timestamptz not null default now(), primary key(user_id, device_id)
    );
  `);
  await db.exec(await migration('20261019150000_personal_reminder_time'));
  await db.exec(await migration('20261022120000_reminder_ownership_and_legacy_streak'));
  const minute = (await db.query(`select extract(hour from timezone('UTC', now()))::int * 60 + extract(minute from timezone('UTC', now()))::int as m`)).rows[0].m;
  const insert = async (id, extra = {}) => {
    const row = { user_id: id, device_id: 'iphone', push_to_start_token: id, reminder_minute: minute, ...extra };
    const fields = Object.keys(row);
    await db.query(`insert into live_activity_devices (${fields.join(',')}) values (${fields.map((_, i) => '$' + (i + 1)).join(',')})`, Object.values(row));
  };
  await insert('registered-before');
  // Applied twice, as a retried deployment would.
  await db.exec(await migration('20261225120000_reminder_word'));
  await db.exec(await migration('20261225120000_reminder_word'));

  await insert('earlier-version');
  await insert('asks', { reminder_word: 'reluctant', reminder_word_misses: 3 });
  await assert.rejects(insert('too-long', { reminder_word: 'x'.repeat(41) }));
  await assert.rejects(insert('empty', { reminder_word: '' }));
  await assert.rejects(insert('negative', { reminder_word: 'a', reminder_word_misses: -1 }));

  // The sender's own query hands the word over, without being replaced.
  const claimed = (await db.query('select * from claim_due_noon_live_activities()')).rows;
  assert.deepEqual(claimed.map((row) => [row.user_id, row.reminder_word, row.reminder_word_misses]).sort(),
    [['asks', 'reluctant', 3], ['earlier-version', null, null], ['registered-before', null, null]]);

  // A newer registration may change the word or take it back; a stale one may not.
  await db.exec(`select set_config('request.jwt', '{"role":"authenticated"}', false)`);
  const word = async () => (await db.query(`select reminder_word from live_activity_devices where user_id='asks'`)).rows[0].reminder_word;
  await db.exec(`update live_activity_devices set reminder_word='stale', updated_at='2020-01-01' where user_id='asks'`);
  assert.equal(await word(), 'reluctant');
  await db.exec(`update live_activity_devices set reminder_word=null, reminder_word_misses=null, updated_at=now() + interval '1 minute' where user_id='asks'`);
  assert.equal(await word(), null);
  console.log('Reminder word migration passed: earlier versions, repeated runs, limits, the sender, stale registrations.');
} finally {
  await db.close();
}
