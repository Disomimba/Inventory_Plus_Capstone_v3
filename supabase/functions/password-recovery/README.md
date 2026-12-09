# Password recovery deployment

Apply `database/phase_password_recovery.sql`, then `database/phase_password_recovery_email.sql`. Apply `database/phase_password_recovery_questions.sql` to enable the security-question option, followed by `database/phase_password_recovery_questions_status.sql` so the Admin profile can show its saved setup status. Deploy this Edge function afterward.

For a project that already has security questions deployed, apply `database/phase_password_recovery_three_questions.sql` before deploying the updated Edge function. Existing two-question challenges expire during the upgrade; saved questions and answer hashes remain in place.

Apply `database/phase_password_recovery_no_password_reuse.sql` and redeploy this Edge function to reject a reset that repeats the current password.

Apply `database/phase_password_recovery_reasons.sql` after `database/repair_login_recovery_username_case.sql`, then redeploy this Edge function. It returns distinct `not_eligible`, `cooldown`, and `hourly_limit` reasons with a retry delay for rate limits. The Edge function also reports `delivery_unavailable` when the email or SMS provider rejects a code. Deploy the database change before the Edge function, then deploy the Flutter app to show the new messages.

Set these Edge Function secrets for email delivery using the existing EmailJS template:

- `EMAILJS_SERVICE_ID`
- `EMAILJS_TEMPLATE_ID`
- `EMAILJS_PUBLIC_KEY`

The template must send to `{{email}}` and display `{{otp_code}}`. `EMAILJS_PRIVATE_KEY` is optional when the EmailJS account requires a private key for server requests. `EMAILJS_ORIGIN` is optional; it defaults to the `http://localhost` origin used by the earlier Flutter email implementation. Copy the existing EmailJS values from your local configuration into Supabase secrets. Do not commit their values.

SMS continues to use `TEXTBEE_API_KEY` and optional `TEXTBEE_DEVICE_ID`.
