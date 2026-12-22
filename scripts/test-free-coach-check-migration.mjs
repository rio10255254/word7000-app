import assert from 'node:assert/strict';
import fs from 'node:fs/promises';
import { pathToFileURL } from 'node:url';

// Checks 20261223120000_free_coach_check.sql on PGlite, on top of every earlier
// migration (no network, no production data):
// node scripts/test-free-coach-check-migration.mjs path/to/@electric-sql/pglite/dist/index.js (tested: 0.5.10)
const runtime = process.argv[2];
if (!runtime) throw new Error('Pass the path to @electric-sql/pglite/dist/index.js');
const { PGlite } = await import(pathToFileURL(runtime).href);
const db = new PGlite();
const root = new URL('../', import.meta.url);
const migrationName = '20261223120000_free_coach_check.sql';
const passed = [];
const uid = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const one = async (sql, params = []) => Object.values((await db.query(sql, params)).rows[0])[0];
const test = async (name, run) => { await run(); passed.push(name); };

try {
  await db.exec(`
    create role anon; create role authenticated; create role service_role bypassrls;
    create schema auth;
    create table auth.users(id uuid primary key, is_anonymous boolean not null default false,
      created_at timestamptz not null default now(), deleted_at timestamptz);
    create function auth.jwt() returns jsonb language sql stable as
      $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
    create function auth.uid() returns uuid language sql stable as $$ select (auth.jwt()->>'sub')::uuid $$;
    grant usage on schema auth, public to anon, authenticated, service_role;
    grant execute on all functions in schema auth to anon, authenticated, service_role;
  `);
  await db.exec(await fs.readFile(new URL('supabase/schema.sql', root), 'utf8'));
  const names = (await fs.readdir(new URL('supabase/migrations/', root))).filter((name) => name.endsWith('.sql')).sort();
  for (const name of names.filter((name) => name <= migrationName)) {
    await db.exec(await fs.readFile(new URL(`supabase/migrations/${name}`, root), 'utf8'));
  }
  // Applying it twice (a rerun) must work too.
  await db.exec(await fs.readFile(new URL(`supabase/migrations/${migrationName}`, root), 'utf8'));
  for (let n = 1; n <= 3; n++) await db.query('insert into auth.users(id) values ($1)', [uid(n)]);

  const claim = (user) => one('select public.claim_free_coach_check($1)', [uid(user)]);
  const giveBack = (user) => one('select public.return_free_coach_check($1)', [uid(user)]);

  await test('Each account gets exactly one', async () => {
    assert.equal(await claim(1), true);
    assert.equal(await claim(1), false);
    assert.equal(await claim(2), true, 'another account has its own');
    assert.equal(await one('select public.claim_free_coach_check(null)'), false);
  });
  await test('One that got no answer comes back, at most five times', async () => {
    assert.equal(await giveBack(3), false, 'nothing claimed yet');
    for (let n = 0; n < 5; n++) {
      assert.equal(await claim(3), true);
      assert.equal(await giveBack(3), true);
      assert.equal(await giveBack(3), false, 'not twice');
    }
    assert.equal(await claim(3), true);
    assert.equal(await giveBack(3), false);
    assert.equal(await claim(3), false);
  });
  await test('Only the service can call them, and nobody else reads the table', async () => {
    for (const role of ['anon', 'authenticated']) {
      await db.exec(`set role ${role}`);
      await assert.rejects(claim(1));
      await assert.rejects(giveBack(1));
      await assert.rejects(db.query('select * from word7000_private.free_coach_checks'));
      await db.exec('reset role');
    }
    await db.exec('set role service_role');
    assert.equal(await claim(1), false);
    await db.exec('reset role');
  });
  await test('Deleting the account deletes the record', async () => {
    await db.query('delete from auth.users where id = $1', [uid(1)]);
    assert.equal(Number(await one('select count(*) from word7000_private.free_coach_checks where user_id = $1', [uid(1)])), 0);
  });
  console.log(`Free coach check: ${passed.length} checks passed\n- ${passed.join('\n- ')}`);
} finally {
  await db.close();
}
