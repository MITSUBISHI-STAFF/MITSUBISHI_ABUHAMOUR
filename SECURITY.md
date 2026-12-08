# Fleet Master - security notes

## What was added to the website

These changes do not alter the layout, colours, text or workflow:

- **Content Security Policy (CSP)** in `index.html`. It only allows scripts from
  the page itself and the two pinned library hosts, blocks `object`/`embed`
  content, and blocks inline event-handler attributes. The page still uses its
  existing inline script and inline styles.
- **Subresource Integrity (SRI)** on the three external scripts:
  `@supabase/supabase-js` is pinned to `2.120.0`; `exceljs` is pinned to `4.4.0`;
  the Excel reader is now `xlsx 0.20.3` from the official SheetJS CDN. If a CDN
  file is changed or tampered with, the browser refuses to run it.
- **Login throttling**: after 5 failed sign-ins the form pauses before the next
  attempt (30 seconds, doubling up to 5 minutes). This is a UI speed bump; the
  real protection is the Supabase rate limit and the database rules below.
- **Stronger password minimum** for changing or resetting a password: 10 characters.
- **Safer attachment links**: announcement links must be `https://` or `blob:`,
  so a malicious value cannot become a `javascript:` link.
- **Role check hardening**: the admin UI check now requires
  `app_metadata.role = 'supervisor'` as well as the admin account. Users cannot
  edit `app_metadata` themselves.
- **Sync pacing**: the shared-data check now runs about every 15 seconds with
  random spacing (instead of every 10 seconds), pauses when the tab is hidden or
  offline, and resumes immediately when the connection returns.

## What must be done in Supabase (one-time)

1. **Turn off public sign-ups.**
   Supabase Dashboard -> Authentication -> Providers -> Email -> disable
   "Allow new users to sign up". Existing users are not affected.

2. **Run `supabase-security.sql`.**
   Supabase Dashboard -> SQL Editor -> New query -> paste the file -> Run.
   It adds restrictive row-level-security policies to `scheduler_state`:
   - supervisor and mechanic accounts may read;
   - only supervisors may insert, update or delete;
   - an account with no role (for example a self-registered account) sees nothing.

   The policies are additive and can be removed with the four `drop policy`
   commands at the bottom of the file.

3. **Test after running it:**
   - sign in as a supervisor, change one schedule cell, reload - the change saves;
   - sign in as a mechanic - the schedule loads but edits are blocked;
   - run the Outlook sales sync - the upload still works.

## Why the publishable key is in the page

`sb_publishable_...` is designed to be public (like the old anon key). It is safe
**only** when row-level security is correct. The key does not grant access by
itself; the policies above and the existing `staff_profiles` / `important-docs`
policies decide what a signed-in user can see or change.

## Remaining items (not changed now)

- **Reset-password function** (Netlify): it checks the reset code server-side,
  but it should have its own per-IP rate limit and, ideally, one-time reset
  codes instead of one shared code. That function is outside this website.
- **Signed attachment links** are valid for a long time. If a link leaks, it
  keeps working until it expires. Shortening the lifetime would require signing
  links again when the page loads.
- **GitHub Pages cannot send custom HTTP security headers** (for example
  `X-Frame-Options` or `Content-Security-Policy` as a header). The CSP is
  delivered with a `<meta>` tag instead. Clickjacking protection is therefore
  limited to what the page can enforce in the browser.
