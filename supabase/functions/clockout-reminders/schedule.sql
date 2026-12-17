-- Runs the clockout-reminders Edge Function every 5 minutes. Each office
-- now sets its own hours, so a reminder can be due at any time of day:
-- clock-attendance saves on every clock-in the 5-minute slot its reminder
-- falls in (30 minutes before the hours end), and each run reminds the
-- records of the slot just reached. Paste into the Supabase SQL Editor once
-- the function is deployed, and run it. Safe to run again: it replaces the
-- old 11:31 AM / 4:31 PM jobs and keeps an existing secret. Everything here
-- is on Supabase's free plan (about 8,600 calls a month of the 500,000).

-- 1. The scheduler and the HTTP client it calls the function with.
create extension if not exists pg_cron;
create extension if not exists pg_net;

-- 2. A random secret that only the cron job and the function know, kept in
--    Vault so it isn't written into the job itself. Made only once.
do $$
begin
  if not exists (
    select 1 from vault.secrets where name = 'clockout_reminder_secret'
  ) then
    perform vault.create_secret(
      replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
      'clockout_reminder_secret'
    );
  end if;
end
$$;

-- 3. The old twice-a-day jobs, if they are there.
select cron.unschedule(jobname)
from cron.job
where jobname in ('clockout-reminders-am', 'clockout-reminders-pm');

-- 4. The run every 5 minutes (pg_cron runs on UTC; the function works out
--    Philippine time itself). Scheduling a job under a name it already has
--    replaces it.
select cron.schedule(
  'clockout-reminders',
  '*/5 * * * *',
  $$
  select net.http_post(
    url := 'https://hksswjhioztqsypbrkjy.supabase.co/functions/v1/clockout-reminders',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-reminder-secret', (
        select decrypted_secret from vault.decrypted_secrets
        where name = 'clockout_reminder_secret'
      )
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 100000
  );
  $$
);

-- 5. With a run every 5 minutes the job history grows by ~290 rows a day:
--    keep 3 days of it (pg_net clears its own responses after 6 hours).
select cron.schedule(
  'cron-history-cleanup',
  '17 19 * * *',
  $$
  delete from cron.job_run_details where end_time < now() - interval '3 days';
  $$
);

-- 6. Shows the secret. The first time only: copy it into Edge Functions →
--    Secrets as CLOCKOUT_REMINDER_SECRET; until then the function refuses
--    the job. (Already set if the old jobs ran.)
select decrypted_secret as clockout_reminder_secret
from vault.decrypted_secrets
where name = 'clockout_reminder_secret';


-- ── Later, if needed ─────────────────────────────────────────────────
-- Recent runs, and what the function answered (newest first):
--   select * from cron.job_run_details order by start_time desc limit 10;
--   select status_code, content, created from net._http_response
--   order by created desc limit 10;
--
-- Stop the reminders:
--   select cron.unschedule('clockout-reminders');
