/** Whole days from one calendar date (YYYY-MM-DD) to another; null for anything else. */
export function daysBetween(from: string | null | undefined, to: string | null | undefined): number | null {
  if (!from || !to || !/^\d{4}-\d{2}-\d{2}$/.test(from) || !/^\d{4}-\d{2}-\d{2}$/.test(to)) return null;
  const days = (Date.parse(`${to}T00:00:00Z`) - Date.parse(`${from}T00:00:00Z`)) / 86_400_000;
  return Number.isFinite(days) ? Math.round(days) : null;
}

/**
 * What the cat says at the daily reminder, on a day nothing was studied yet:
 * as it is on Today after so many days without a word (CatLife in the app).
 * `line` replaces "20 more words to reach the goal" once a goal is too much
 * to ask.
 */
export function catReminder(days: number | null, chinese: boolean): { title: string; line?: string } {
  if (days === null || days <= 1) {
    return { title: chinese ? '開飯時間。碗在這裡' : 'Dinner time. The bowl is over here' };
  }
  if (days === 2) {
    return { title: chinese ? '昨天碗也是空的。我只是提一下' : 'The bowl was empty yesterday too. Just saying' };
  }
  if (days < 7) {
    return {
      title: chinese ? '沒力氣罵你了……' : 'Too weak to scold you…',
      line: chinese ? '學 1 個字，傻貓就有力氣' : 'One word gets Silly Cat going',
    };
  }
  if (days < 30) {
    return {
      title: chinese ? '傻貓奄奄一息（演的）' : "Silly Cat is at death's door (acting)",
      line: chinese ? '學 1 個字，牠就睜開眼睛' : 'One word and it opens its eyes',
    };
  }
  return {
    title: chinese ? 'Zzz……誰？' : "Zzz… who's there?",
    line: chinese ? '學 1 個字，叫醒傻貓' : 'One word wakes Silly Cat',
  };
}
