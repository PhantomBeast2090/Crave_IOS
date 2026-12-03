-- =============================================================================
-- 017_campus_market_metadata.sql
-- STATUS: PROPOSED VERSION-CONTROLLED MIGRATION (DO NOT APPLY WITHOUT APPROVAL)
--
-- 1. WHY REQUIRED:
--    The Crave Campus Street Market experience adds spatial quad map pins,
--    campus zone grouping ("North Quad", "Java Green", "Evergreen Food Court",
--    etc.), vendor stall taglines, pastel stall accent tokens, and optional
--    live wait/queue metrics while keeping every field nullable for backward
--    compatibility with existing outlets and the Android client.
--
-- 2. FEATURES USING IT:
--    - Student Spatial Campus Market Map (`SpatialMarketMapView`): `campus_zone`,
--      `stall_tagline`, `stall_accent`, `map_x`, `map_y`, `estimated_wait_minutes`
--    - Home Discover & Outlet Directory (`HomeView`, `OutletListView`, `OutletDetailView`)
--    - Student Campus Zone Preference (`OnboardingView`, `ProfileView`):
--      `profiles.preferred_campus_zone`
--
-- 3. TABLES / INDEXES CHANGED:
--    - `public.outlets`: adds 7 nullable columns (`campus_zone`, `stall_tagline`,
--      `stall_accent`, `map_x`, `map_y`, `estimated_wait_minutes`,
--      `current_queue_size`) with strict CHECK constraints + partial index.
--    - `public.profiles`: adds nullable `preferred_campus_zone`.
--
-- 4. SECURITY / RLS IMPACT:
--    - No RLS policies are weakened.
--    - `public.outlets` retains public read-only SELECT and admin/vendor write gates.
--    - `public.profiles` retains user-own-row RLS; `role` mutation remains blocked.
--    - No client-provided prices, payment fields, or privileged flags are added.
--
-- 5. VALIDATION SQL (run after approved apply):
--    SELECT column_name, data_type, is_nullable
--    FROM information_schema.columns
--    WHERE table_schema = 'public'
--      AND table_name IN ('outlets', 'profiles')
--      AND column_name IN (
--        'campus_zone', 'stall_tagline', 'stall_accent',
--        'map_x', 'map_y', 'estimated_wait_minutes', 'current_queue_size',
--        'preferred_campus_zone'
--      );
--
-- 6. ROLLBACK SQL:
--    DROP INDEX IF EXISTS public.idx_outlets_campus_zone;
--    ALTER TABLE public.outlets
--      DROP COLUMN IF EXISTS campus_zone,
--      DROP COLUMN IF EXISTS stall_tagline,
--      DROP COLUMN IF EXISTS stall_accent,
--      DROP COLUMN IF EXISTS map_x,
--      DROP COLUMN IF EXISTS map_y,
--      DROP COLUMN IF EXISTS estimated_wait_minutes,
--      DROP COLUMN IF EXISTS current_queue_size;
--    ALTER TABLE public.profiles
--      DROP COLUMN IF EXISTS preferred_campus_zone;
-- =============================================================================

ALTER TABLE public.outlets
    ADD COLUMN IF NOT EXISTS campus_zone TEXT,
    ADD COLUMN IF NOT EXISTS stall_tagline TEXT,
    ADD COLUMN IF NOT EXISTS stall_accent TEXT,
    ADD COLUMN IF NOT EXISTS map_x DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS map_y DOUBLE PRECISION,
    ADD COLUMN IF NOT EXISTS estimated_wait_minutes INTEGER,
    ADD COLUMN IF NOT EXISTS current_queue_size INTEGER;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'outlets_stall_accent_check'
    ) THEN
        ALTER TABLE public.outlets
            ADD CONSTRAINT outlets_stall_accent_check
            CHECK (
                stall_accent IS NULL
                OR stall_accent IN ('orange', 'chartreuse', 'lavender', 'aqua', 'sun')
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'outlets_map_coords_check'
    ) THEN
        ALTER TABLE public.outlets
            ADD CONSTRAINT outlets_map_coords_check
            CHECK (
                (map_x IS NULL OR (map_x >= 0.0 AND map_x <= 1.0))
                AND (map_y IS NULL OR (map_y >= 0.0 AND map_y <= 1.0))
            );
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'outlets_wait_queue_non_negative_check'
    ) THEN
        ALTER TABLE public.outlets
            ADD CONSTRAINT outlets_wait_queue_non_negative_check
            CHECK (
                (estimated_wait_minutes IS NULL OR estimated_wait_minutes >= 0)
                AND (current_queue_size IS NULL OR current_queue_size >= 0)
            );
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_outlets_campus_zone
    ON public.outlets (campus_zone)
    WHERE campus_zone IS NOT NULL;

ALTER TABLE public.profiles
    ADD COLUMN IF NOT EXISTS preferred_campus_zone TEXT;

COMMENT ON COLUMN public.outlets.campus_zone IS
    'Campus Street Market zone label (e.g. North Quad, Java Green, Evergreen Food Court).';
COMMENT ON COLUMN public.outlets.stall_tagline IS
    'Short editorial tagline rendered on market stall cards.';
COMMENT ON COLUMN public.outlets.stall_accent IS
    'Controlled Crave market palette key: orange | chartreuse | lavender | aqua | sun.';
COMMENT ON COLUMN public.outlets.map_x IS
    'Normalized horizontal coordinate [0.0, 1.0] for the Campus Street Market spatial map.';
COMMENT ON COLUMN public.outlets.map_y IS
    'Normalized vertical coordinate [0.0, 1.0] for the Campus Street Market spatial map.';
