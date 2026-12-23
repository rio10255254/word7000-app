import fs from 'node:fs';
import { describe, expect, it } from 'vitest';

const server = fs.readFileSync('supabase/functions/ai/index.ts', 'utf8');

describe('One free speaking check', () => {
  const free = server.slice(server.indexOf('async function freeCoachCheck'), server.indexOf('/** A whole-number limit'));

  it('is the only task an account without Plus may ask for', () => {
    expect(server).toContain("if (!subscribed) return task === 'coach' ? await freeCoachCheck(service, user, body.input, apiKey) : reply({ error: 'plus_required' }, 403);");
    // Guests never get here.
    expect(server.indexOf('is_anonymous')).toBeLessThan(server.indexOf('freeCoachCheck('));
  });

  it('is claimed before Claude is asked and given back when no answer comes', () => {
    expect(free.indexOf("rpc('claim_free_coach_check'")).toBeLessThan(free.indexOf('await complete('));
    expect(free).toContain("if (granted !== true) return reply({ error: 'plus_required' }, 403);");
    expect(free.slice(free.indexOf('} catch (error) {'))).toContain('await giveBack();');
  });

  it('counts towards the service-wide ceiling, not the daily allowance', () => {
    expect(free).toContain("rpc('count_ai_request_today')");
    expect(free).not.toContain('consume_ai_quota_for');
  });
});
