# Fleet Master Web Push

Apply fleet-push.sql in the Fleet Master project, then deploy the fleet-push Edge Function with the configuration in config.toml. Deploy only that function. No Netlify or scheduled polling is needed. Never commit credentials or export the generated signing keys.

The SQL trigger uses pg_net after a saved update of the main scheduler row. The Edge Function accepts either a one-use job ID created by the trigger or a staff access token verified with Supabase Auth. The database generates no job when no subscribed user matches. Signing keys are created once on the first authenticated configuration request and are kept in a server-only table. Keep these keys across releases.

New announcements go to subscribed staff. New approvals, directly entered current or future leave, default shift changes and current or future daily shift overrides go to the affected staff account. For personal alerts the normalized roster name must uniquely match the account email at abuh.local. For exceptions an administrator can set fleet_staff_id in the account's app_metadata to the exact roster ID. Never use display names for authorization.

On each device open Alerts and choose Enable push. Approve notifications and check the confirmation alert. On an iPhone or iPad first launch the app from the Home Screen. Use Turn off to unregister a device. Signing out keeps notifications enabled on this device. Signing in with a different account unsubscribes the previous account locally. On shared devices, turn off alerts before signing out. Expired push endpoints are removed when delivery returns 404 or 410. Delivery is best effort. A failed job does not block schedule saves. Review Edge Function logs for delivery failures and check Supabase usage limits.

To pause dispatch without deleting subscriptions or changing schedules, disable the fm_push_on_save trigger on public.scheduler_state. To resume, enable that trigger.

## Branch updates

After fleet-push.sql, run workshop.sql, rotation.sql and duty.sql. Deploy the fleet-push function including duty.js. Run node tools/build-lube.mjs whenever the browser's lube rules change and redeploy the function. The worker uses the same rotation, exceptions, leave and holidays as the calendar. The two cron jobs use GMT at 15:00 and 02:00, corresponding to 18:00 the evening before and 05:00 on duty day in Qatar.

Supervisors preview a future month in Settings → Shift planning. Publishing stores monthlyShifts by YYYY-MM. Approved leave, holidays, closed days and daily overrides take precedence. The roster still controls the underlying defaults. The previous early mechanic rotates to evening, except when a supervisor selects a replacement manually. Explicit monthly assignments are applied only to the month confirmed. Refresh older clients before editing.

Home → Tools & supplies records issues and returns by authenticated staff ID. All staff can see outstanding loans. Supervisors see team history. Staff can review their own activity. The last 90 days are shown, and older entries remain stored. Use a unique tool number when several tools have the same name.

Home → Announcements keeps existing notices and permanent notes. New notices use fm_board for audience controls, manual translations, publication and expiry in Qatar time, and per-version receipts. Opening the message registers an open. Acknowledgement requires a separate action. Editing a notice starts a fresh set of receipts. Supervisors manage all notices, including scheduled and expired ones. The publication job checks for due notices each minute. Existing attachment links remain shareable by anyone who has the link.

Home → Insights compares cumulative imports with targets. The forecast scales reported service sales by working days elapsed. Required daily sales use the gap divided by working days after today. Stale or missing imports affect results. The overtime calculator uses one estimated hourly rate and stores no pay rates.
