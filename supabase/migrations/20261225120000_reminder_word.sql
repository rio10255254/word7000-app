-- The daily reminder asks about one word waiting for review. Optional: earlier
-- app versions leave both empty and keep the usual text.
alter table public.live_activity_devices
  add column if not exists reminder_word text,
  add column if not exists reminder_word_misses integer;

alter table public.live_activity_devices
  drop constraint if exists live_activity_devices_reminder_word_shape;
alter table public.live_activity_devices
  add constraint live_activity_devices_reminder_word_shape
    check ((reminder_word is null or length(reminder_word) between 1 and 40)
      and (reminder_word_misses is null or reminder_word_misses between 0 and 999)) not valid;
