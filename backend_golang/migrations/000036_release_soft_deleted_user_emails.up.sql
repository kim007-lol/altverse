-- Release email & username held by legacy soft-deleted usr_users rows
-- (deleted_at IS NOT NULL) so users can re-register or sign up with Google
-- without hitting SQLSTATE 23505 on usr_users_email_key.
DELETE FROM usr_social_accounts
WHERE user_id IN (
    SELECT id FROM usr_users WHERE deleted_at IS NOT NULL
);

DELETE FROM usr_refresh_tokens
WHERE user_id IN (
    SELECT id FROM usr_users WHERE deleted_at IS NOT NULL
);

UPDATE usr_users
SET
    email = 'deleted+' || id::text || '@deleted.altverse.local',
    username = NULL,
    updated_at = NOW()
WHERE deleted_at IS NOT NULL
  AND email NOT LIKE 'deleted+%@deleted.altverse.local';
