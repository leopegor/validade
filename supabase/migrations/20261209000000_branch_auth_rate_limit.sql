CREATE SCHEMA IF NOT EXISTS branch_auth_private;
REVOKE ALL ON SCHEMA branch_auth_private FROM PUBLIC;

CREATE TABLE IF NOT EXISTS branch_auth_private.attempts (
    subject text NOT NULL,
    window_start timestamptz NOT NULL,
    attempts integer NOT NULL DEFAULT 1,
    PRIMARY KEY (subject, window_start)
);
CREATE INDEX IF NOT EXISTS branch_auth_attempts_window_idx
    ON branch_auth_private.attempts (window_start);

CREATE OR REPLACE FUNCTION public.take_branch_auth_attempt(
    attempt_key text, max_attempts integer
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    current_window timestamptz := date_bin('15 minutes', now(), '2000-01-01'::timestamptz);
    used integer;
BEGIN
    IF attempt_key IS NULL OR attempt_key !~ '^[0-9a-f]{64}$'
        OR max_attempts IS NULL OR max_attempts NOT BETWEEN 1 AND 10 THEN
        RETURN false;
    END IF;

    DELETE FROM branch_auth_private.attempts
    WHERE window_start < current_window - interval '1 day';

    INSERT INTO branch_auth_private.attempts AS counters (subject, window_start)
    VALUES (attempt_key, current_window)
    ON CONFLICT (subject, window_start) DO UPDATE
        SET attempts = counters.attempts + 1
        WHERE counters.attempts < max_attempts
    RETURNING attempts INTO used;

    RETURN used IS NOT NULL;
END;
$$;

REVOKE ALL ON FUNCTION public.take_branch_auth_attempt(text, integer)
    FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.take_branch_auth_attempt(text, integer)
    TO service_role;
