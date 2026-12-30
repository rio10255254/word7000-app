import { describe, expect, it } from 'vitest';
import { catReminder, daysBetween } from '../supabase/functions/send-streak-live-activities/cat';

describe('the cat at the daily reminder', () => {
  it('counts whole days across months and clock changes', () => {
    expect(daysBetween('2026-12-29', '2026-12-30')).toBe(1);
    expect(daysBetween('2026-02-27', '2026-03-01')).toBe(2);
    expect(daysBetween('2026-03-07', '2026-03-09')).toBe(2);
    for (const odd of [null, undefined, '', 'yesterday', '2026-13-40']) expect(daysBetween(odd, '2026-12-30')).toBeNull();
  });

  it('gets worse as it does in the app, and then asks for one word', () => {
    const titles = [null, 1, 2, 3, 6, 7, 29, 30, 400].map((days) => catReminder(days, true));
    expect(new Set(titles.map((said) => said.title)).size).toBe(5);
    expect(titles.map((said) => said.line !== undefined)).toEqual([false, false, false, true, true, true, true, true, true]);
    expect(titles[3]).toEqual(titles[4]);
    expect(titles[5]).toEqual(titles[6]);
    for (const days of [1, 2, 5, 20, 60]) {
      expect(catReminder(days, false).title).not.toMatch(/[一-鿿]/);
      // One line on the lock screen.
      expect(catReminder(days, true).title.length).toBeLessThanOrEqual(18);
      expect(catReminder(days, false).title.length).toBeLessThanOrEqual(48);
    }
  });
});
