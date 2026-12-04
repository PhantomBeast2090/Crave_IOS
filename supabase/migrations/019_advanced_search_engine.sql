-- =============================================================================
-- 019_advanced_search_engine.sql
-- STATUS: PROPOSED VERSION-CONTROLLED MIGRATION (DO NOT APPLY WITHOUT APPROVAL)
--
-- 1. WHY REQUIRED:
--    Audit of the live `search_food` RPC (`004_catalogue_harden.sql`) against
--    the production catalog (9 outlets, 62 categories, 1,397 food items) showed:
--      a) It relies on literal `ILIKE '%q%'` across `name`, `description`, `tags`
--         only — returning 0 rows for Indian spelling variants/typos like
--         `biriyani`, `panner`, `chilly chicken`, `dossa`, `shawrma`.
--      b) It returns 0 rows when searching outlet names (e.g. `evergreen`,
--         `java green`, `google food park`).
--      c) `ORDER BY` is placed outside `jsonb_agg(...)`, which sorts the single
--         aggregated row rather than items inside the JSON array unless ordered
--         inside a subquery first.
--      d) No outlet search, grouped autocomplete suggestions, pagination offsets,
--         or privacy-conscious search analytics / real trending searches exist.
--
-- 2. FEATURES USING IT:
--    - Unified Food & Outlet Search (`ALL | DISHES | OUTLETS`)
--    - Live Debounced Autocomplete Suggestions (`get_search_suggestions`)
--    - Real Aggregated Trending Searches (`get_trending_searches`)
--    - Privacy-Conscious Search Telemetry (`log_search_event` -> `search_events`)
--    - Indian Culinary Synonym & Transliteration Expansion (`search_synonyms`)
--
-- 3. TABLES / INDEXES / FUNCTIONS CHANGED:
--    - Extension: `pg_trgm` (already enabled in 004, asserted idempotently)
--    - Indexes on `public.food_items`, `public.outlets`, `public.categories`
--    - Table `public.search_synonyms` (seeded with canonical campus aliases)
--    - Table `public.search_events` (anonymized/own search analytics + RLS)
--    - Functions: `normalize_search_query`, `search_dishes_v2`,
--      `search_outlets_v2`, `get_search_suggestions`, `get_trending_searches`,
--      `log_search_event`
--
-- 4. SECURITY / RLS IMPACT:
--    - Student-facing read RPCs enforce `deleted_at IS NULL`, `outlets.is_active = true`,
--      and `food_items.is_available = true` (unless privileged vendor/admin or
--      explicitly requested inside availability-aware filters).
--    - `search_synonyms` is public read (`SELECT USING (true)`), admin-only write.
--    - `search_events` restricts `INSERT` to `auth.uid()` (own or null user_id),
--      and restricts `SELECT` strictly to `is_admin() OR user_id = auth.uid()`.
--      Aggregate trending searches expose ONLY normalized query text & counts
--      with minimum threshold (`>= 2` distinct events), never private user IDs.
--    - No client-provided prices or payment fields are accepted or trusted.
--
-- 5. VALIDATION QUERIES (run after approved apply):
--    SELECT proname FROM pg_proc
--    WHERE pronamespace = 'public'::regnamespace
--      AND proname IN (
--        'normalize_search_query', 'search_dishes_v2', 'search_outlets_v2',
--        'get_search_suggestions', 'get_trending_searches', 'log_search_event'
--      );
--    SELECT public.search_dishes_v2('biriyani', NULL, NULL, NULL, NULL, false, true, 'RELEVANCE', 10, 0);
--    SELECT public.search_outlets_v2('evergreen', false, NULL, NULL, 'RELEVANCE', 10, 0);
--    SELECT public.get_search_suggestions('chick', 10);
--    SELECT public.get_trending_searches(7, 8);
--
-- 6. ROLLBACK SQL:
--    DROP FUNCTION IF EXISTS public.log_search_event(TEXT, TEXT, TEXT, TEXT, INT, TEXT, UUID, INT);
--    DROP FUNCTION IF EXISTS public.get_trending_searches(INT, INT);
--    DROP FUNCTION IF EXISTS public.get_search_suggestions(TEXT, INT);
--    DROP FUNCTION IF EXISTS public.search_outlets_v2(TEXT, BOOLEAN, TEXT, DECIMAL, TEXT, INT, INT);
--    DROP FUNCTION IF EXISTS public.search_dishes_v2(TEXT, UUID, TEXT, BOOLEAN, DECIMAL, BOOLEAN, BOOLEAN, TEXT, INT, INT);
--    DROP FUNCTION IF EXISTS public.normalize_search_query(TEXT);
--    DROP TABLE IF EXISTS public.search_events;
--    DROP TABLE IF EXISTS public.search_synonyms;
--    DROP INDEX IF EXISTS public.idx_food_items_available_veg_popular;
--    DROP INDEX IF EXISTS public.idx_food_items_available_price;
--    DROP INDEX IF EXISTS public.idx_categories_name_trgm;
--    DROP INDEX IF EXISTS public.idx_outlets_description_trgm;
--    DROP INDEX IF EXISTS public.idx_outlets_name_trgm;
--    DROP INDEX IF EXISTS public.idx_food_items_fts;
--    DROP INDEX IF EXISTS public.idx_food_items_description_trgm;
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS pg_trgm;

-- -----------------------------------------------------------------------------
-- SECTION 1: ADDITIVE SEARCH INDEXES
-- -----------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_food_items_description_trgm
    ON public.food_items USING gin (description gin_trgm_ops)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_food_items_fts
    ON public.food_items USING gin (
        to_tsvector('simple', coalesce(name, '') || ' ' || coalesce(description, ''))
    )
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_outlets_name_trgm
    ON public.outlets USING gin (name gin_trgm_ops)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_outlets_description_trgm
    ON public.outlets USING gin (description gin_trgm_ops)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_categories_name_trgm
    ON public.categories USING gin (name gin_trgm_ops);

CREATE INDEX IF NOT EXISTS idx_food_items_available_price
    ON public.food_items (is_available, price)
    WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS idx_food_items_available_veg_popular
    ON public.food_items (is_available, is_veg, is_popular)
    WHERE deleted_at IS NULL;

-- -----------------------------------------------------------------------------
-- SECTION 2: CANONICAL FOOD SYNONYMS TABLE
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.search_synonyms (
    id            UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    term          TEXT NOT NULL UNIQUE,
    canonical     TEXT NOT NULL,
    category_hint TEXT,
    created_at    TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT search_synonyms_nonempty_check
        CHECK (char_length(trim(term)) > 0 AND char_length(trim(canonical)) > 0)
);

ALTER TABLE public.search_synonyms ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Anyone can read search synonyms" ON public.search_synonyms;
CREATE POLICY "Anyone can read search synonyms"
    ON public.search_synonyms FOR SELECT
    USING (true);

DROP POLICY IF EXISTS "Admins manage search synonyms" ON public.search_synonyms;
CREATE POLICY "Admins manage search synonyms"
    ON public.search_synonyms FOR ALL
    USING (is_admin())
    WITH CHECK (is_admin());

INSERT INTO public.search_synonyms (term, canonical, category_hint) VALUES
    ('biriyani',   'biryani',    'Biryani'),
    ('briyani',    'biryani',    'Biryani'),
    ('biryani',    'biryani',    'Biryani'),
    ('panner',     'paneer',     'Indian Veg Gravy'),
    ('panir',      'paneer',     'Indian Veg Gravy'),
    ('chilly',     'chilli',     'Chinese'),
    ('chili',      'chilli',     'Chinese'),
    ('omelet',     'omelette',   'Bread Omelette'),
    ('omlette',    'omelette',   'Bread Omelette'),
    ('omlet',      'omelette',   'Bread Omelette'),
    ('parota',     'parotta',    'Parotta'),
    ('porotta',    'parotta',    'Parotta'),
    ('barotta',    'parotta',    'Parotta'),
    ('chaat',      'chat',       'Chat'),
    ('dhal',       'dal',        'Indian Veg Gravy'),
    ('daal',       'dal',        'Indian Veg Gravy'),
    ('kabab',      'kebab',      'Tandoori'),
    ('shawrma',    'shawarma',   'Shawarma'),
    ('shwarma',    'shawarma',   'Shawarma'),
    ('momos',      'momo',       'Momo''s'),
    ('dossa',      'dosa',       'Signature Dosa'),
    ('dosai',      'dosa',       'Signature Dosa'),
    ('idly',       'idli',       'South Indian'),
    ('chapathi',   'chapati',    'Indian Bread'),
    ('chappathi',  'chapati',    'Indian Bread'),
    ('rotti',      'roti',       'Indian Bread'),
    ('chiken',     'chicken',    NULL),
    ('chikken',    'chicken',    NULL),
    ('noodels',    'noodles',    'Noodles'),
    ('sandwitch',  'sandwich',   'Sandwich'),
    ('burgr',      'burger',     'Burger'),
    ('maggi',      'maggie',     'Maggi / Sweet Corn'),
    ('coffe',      'coffee',     'Cold Beverage'),
    ('lassy',      'lassi',      'Real Lassi')
ON CONFLICT (term) DO NOTHING;

-- -----------------------------------------------------------------------------
-- SECTION 3: PRIVACY-CONSCIOUS SEARCH ANALYTICS TABLE
-- -----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS public.search_events (
    id                   UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id              UUID REFERENCES auth.users(id) ON DELETE SET NULL,
    event_type           TEXT NOT NULL CHECK (
        event_type IN (
            'search_initiated',
            'suggestion_selected',
            'tab_selected',
            'result_clicked',
            'add_to_cart',
            'zero_results'
        )
    ),
    query_normalized     TEXT NOT NULL CHECK (char_length(query_normalized) <= 120),
    intent_type          TEXT CHECK (intent_type IS NULL OR char_length(intent_type) <= 40),
    active_tab           TEXT CHECK (active_tab IS NULL OR active_tab IN ('ALL', 'DISHES', 'OUTLETS')),
    result_count         INTEGER NOT NULL DEFAULT 0 CHECK (result_count >= 0),
    selected_entity_type TEXT CHECK (selected_entity_type IS NULL OR selected_entity_type IN ('dish', 'outlet', 'category', 'suggestion')),
    selected_entity_id   UUID,
    latency_ms           INTEGER CHECK (latency_ms IS NULL OR latency_ms >= 0),
    created_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_search_events_created
    ON public.search_events (created_at DESC);

CREATE INDEX IF NOT EXISTS idx_search_events_trending
    ON public.search_events (event_type, created_at DESC, query_normalized)
    WHERE event_type = 'search_initiated' AND result_count > 0;

ALTER TABLE public.search_events ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Users log own or anonymous search events" ON public.search_events;
CREATE POLICY "Users log own or anonymous search events"
    ON public.search_events FOR INSERT
    WITH CHECK (
        auth.uid() IS NOT NULL
        AND (user_id IS NULL OR user_id = auth.uid())
    );

DROP POLICY IF EXISTS "Admins or owners read search events" ON public.search_events;
CREATE POLICY "Admins or owners read search events"
    ON public.search_events FOR SELECT
    USING (is_admin() OR user_id = auth.uid());

-- -----------------------------------------------------------------------------
-- SECTION 4: NORMALIZATION HELPER
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.normalize_search_query(p_raw TEXT)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT trim(
        regexp_replace(
            regexp_replace(lower(coalesce(p_raw, '')), '[^a-z0-9&\-\s]+', ' ', 'g'),
            '\s+',
            ' ',
            'g'
        )
    );
$$;

-- -----------------------------------------------------------------------------
-- SECTION 5: WEIGHTED DISH SEARCH RPC (`search_dishes_v2`)
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.search_dishes_v2(
    p_query           TEXT    DEFAULT '',
    p_outlet_id       UUID    DEFAULT NULL,
    p_category        TEXT    DEFAULT NULL,
    p_is_veg          BOOLEAN DEFAULT NULL,
    p_max_price       DECIMAL DEFAULT NULL,
    p_bestseller_only BOOLEAN DEFAULT false,
    p_available_only  BOOLEAN DEFAULT true,
    p_sort            TEXT    DEFAULT 'RELEVANCE',
    p_limit           INT     DEFAULT 30,
    p_offset          INT     DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_q             TEXT := public.normalize_search_query(p_query);
    v_canonical     TEXT := '';
    v_limit         INT  := GREATEST(1, LEAST(coalesce(p_limit, 30), 100));
    v_offset        INT  := GREATEST(0, coalesce(p_offset, 0));
    v_is_privileged BOOLEAN := is_admin() OR is_vendor();
    v_items         JSONB;
    v_total         INT;
BEGIN
    -- Expand token-level Indian food synonyms cleanly without altering digits.
    SELECT coalesce(
        string_agg(coalesce(syn.canonical, tok), ' '),
        ''
    ) INTO v_canonical
    FROM unnest(string_to_array(v_q, ' ')) WITH ORDINALITY AS t(tok, ord)
    LEFT JOIN public.search_synonyms syn ON syn.term = tok
    WHERE tok <> '';

    WITH scored AS (
        SELECT
            fi.id,
            fi.name,
            fi.description,
            fi.image_url,
            fi.price,
            fi.is_veg,
            fi.is_available,
            fi.prep_time_minutes,
            fi.is_popular,
            fi.is_recommended,
            fi.rating,
            fi.total_reviews,
            fi.tags,
            fi.outlet_id,
            out.name       AS outlet_name,
            out.is_open    AS is_outlet_open,
            fi.category_id,
            cat.name       AS category_name,
            (
                CASE WHEN v_q = '' THEN 10.0 ELSE
                    (CASE
                        WHEN lower(fi.name) = v_q OR lower(fi.name) = v_canonical THEN 45.0
                        WHEN lower(fi.name) LIKE v_q || '%' OR lower(fi.name) LIKE v_canonical || '%' THEN 28.0
                        WHEN lower(fi.name) LIKE '%' || v_q || '%' OR lower(fi.name) LIKE '%' || v_canonical || '%' THEN 22.0
                        ELSE 0.0
                    END)
                    + (GREATEST(
                        word_similarity(v_q, lower(fi.name)),
                        word_similarity(v_canonical, lower(fi.name))
                      ) * 20.0)
                    + (CASE
                        WHEN lower(out.name) LIKE '%' || v_q || '%' THEN 12.0
                        WHEN lower(cat.name) LIKE '%' || v_q || '%' OR lower(cat.name) LIKE '%' || v_canonical || '%' THEN 10.0
                        WHEN lower(coalesce(fi.description, '')) LIKE '%' || v_canonical || '%' THEN 8.0
                        ELSE 0.0
                    END)
                END
                + (CASE WHEN fi.is_popular THEN 9.0 ELSE 0.0 END)
                + (CASE WHEN fi.is_recommended THEN 3.0 ELSE 0.0 END)
                + (CASE WHEN fi.is_available AND out.is_open THEN 12.0
                        WHEN fi.is_available THEN 4.0
                        ELSE 0.0 END)
                + LEAST(coalesce(fi.rating, 0.0) * 1.2, 6.0)
            )::DOUBLE PRECISION AS search_score
        FROM public.food_items fi
        JOIN public.outlets    out ON out.id = fi.outlet_id
        JOIN public.categories cat ON cat.id = fi.category_id
        WHERE fi.deleted_at IS NULL
          AND out.deleted_at IS NULL
          AND (
              v_is_privileged
              OR (
                  out.is_active = true
                  AND (NOT coalesce(p_available_only, true) OR fi.is_available = true)
              )
          )
          AND (p_outlet_id IS NULL OR fi.outlet_id = p_outlet_id)
          AND (p_category  IS NULL OR cat.name ILIKE p_category)
          AND (p_is_veg    IS NULL OR fi.is_veg = p_is_veg)
          AND (p_max_price IS NULL OR fi.price <= p_max_price)
          AND (NOT coalesce(p_bestseller_only, false) OR fi.is_popular = true)
          AND (
              v_q = ''
              OR fi.name ILIKE '%' || v_q || '%'
              OR fi.name ILIKE '%' || v_canonical || '%'
              OR coalesce(fi.description, '') ILIKE '%' || v_canonical || '%'
              OR cat.name ILIKE '%' || v_canonical || '%'
              OR out.name ILIKE '%' || v_q || '%'
              OR word_similarity(v_q, lower(fi.name)) >= 0.34
              OR word_similarity(v_canonical, lower(fi.name)) >= 0.34
              OR EXISTS (
                  SELECT 1 FROM unnest(fi.tags) tag
                  WHERE tag ILIKE '%' || v_q || '%' OR tag ILIKE '%' || v_canonical || '%'
              )
          )
    ),
    ordered AS (
        SELECT *
        FROM scored
        ORDER BY
            CASE WHEN p_sort = 'PRICE_LOW_TO_HIGH'  THEN price END ASC NULLS LAST,
            CASE WHEN p_sort = 'PRICE_HIGH_TO_LOW' THEN price END DESC NULLS LAST,
            CASE WHEN p_sort = 'RATING'            THEN rating END DESC NULLS LAST,
            CASE WHEN p_sort = 'POPULARITY'        THEN (CASE WHEN is_popular THEN 1 ELSE 0 END) END DESC NULLS LAST,
            search_score DESC,
            is_popular DESC,
            rating DESC,
            name ASC
    ),
    paged AS (
        SELECT * FROM ordered LIMIT v_limit OFFSET v_offset
    )
    SELECT
        (SELECT count(*)::INT FROM scored),
        coalesce((SELECT jsonb_agg(row_to_json(paged.*)) FROM paged), '[]'::jsonb)
    INTO v_total, v_items;

    RETURN jsonb_build_object(
        'total_count', coalesce(v_total, 0),
        'limit', v_limit,
        'offset', v_offset,
        'items', coalesce(v_items, '[]'::jsonb)
    );
END;
$$;

-- -----------------------------------------------------------------------------
-- SECTION 6: WEIGHTED OUTLET SEARCH RPC (`search_outlets_v2`)
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.search_outlets_v2(
    p_query      TEXT    DEFAULT '',
    p_open_only  BOOLEAN DEFAULT false,
    p_category   TEXT    DEFAULT NULL,
    p_min_rating DECIMAL DEFAULT NULL,
    p_sort       TEXT    DEFAULT 'RELEVANCE',
    p_limit      INT     DEFAULT 20,
    p_offset     INT     DEFAULT 0
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_q      TEXT := public.normalize_search_query(p_query);
    v_limit  INT  := GREATEST(1, LEAST(coalesce(p_limit, 20), 50));
    v_offset INT  := GREATEST(0, coalesce(p_offset, 0));
    v_items  JSONB;
    v_total  INT;
BEGIN
    WITH matching_dishes AS (
        SELECT
            fi.outlet_id,
            count(*)::INT AS dish_count
        FROM public.food_items fi
        JOIN public.categories cat ON cat.id = fi.category_id
        WHERE fi.deleted_at IS NULL
          AND fi.is_available = true
          AND (p_category IS NULL OR cat.name ILIKE p_category)
          AND (
              v_q = ''
              OR fi.name ILIKE '%' || v_q || '%'
              OR cat.name ILIKE '%' || v_q || '%'
              OR word_similarity(v_q, lower(fi.name)) >= 0.36
          )
        GROUP BY fi.outlet_id
    ),
    scored AS (
        SELECT
            out.id,
            out.name,
            out.description,
            out.image_url,
            out.is_open,
            out.is_active,
            out.rating,
            out.total_reviews,
            out.categories,
            coalesce(md.dish_count, 0) AS matching_dish_count,
            (
                CASE WHEN v_q = '' THEN 10.0 ELSE
                    (CASE
                        WHEN lower(out.name) = v_q THEN 48.0
                        WHEN lower(out.name) LIKE v_q || '%' THEN 32.0
                        WHEN lower(out.name) LIKE '%' || v_q || '%' THEN 26.0
                        ELSE 0.0
                    END)
                    + (word_similarity(v_q, lower(out.name)) * 22.0)
                    + (CASE WHEN coalesce(out.description, '') ILIKE '%' || v_q || '%' THEN 8.0 ELSE 0.0 END)
                END
                + (CASE WHEN out.is_open THEN 16.0 ELSE 0.0 END)
                + LEAST(coalesce(md.dish_count, 0) * 2.5, 14.0)
                + LEAST(coalesce(out.rating, 0.0) * 1.6, 8.0)
            )::DOUBLE PRECISION AS search_score
        FROM public.outlets out
        LEFT JOIN matching_dishes md ON md.outlet_id = out.id
        WHERE out.deleted_at IS NULL
          AND out.is_active = true
          AND (NOT coalesce(p_open_only, false) OR out.is_open = true)
          AND (p_min_rating IS NULL OR coalesce(out.rating, 0.0) >= p_min_rating)
          AND (
              p_category IS NULL
              OR coalesce(md.dish_count, 0) > 0
              OR EXISTS (
                  SELECT 1 FROM unnest(out.categories) c WHERE c ILIKE p_category
              )
          )
          AND (
              v_q = ''
              OR out.name ILIKE '%' || v_q || '%'
              OR coalesce(out.description, '') ILIKE '%' || v_q || '%'
              OR word_similarity(v_q, lower(out.name)) >= 0.34
              OR coalesce(md.dish_count, 0) > 0
          )
    ),
    ordered AS (
        SELECT *
        FROM scored
        ORDER BY
            CASE WHEN p_sort = 'RATING'       THEN rating END DESC NULLS LAST,
            CASE WHEN p_sort = 'AVAILABILITY' THEN (CASE WHEN is_open THEN 1 ELSE 0 END) END DESC,
            CASE WHEN p_sort = 'POPULARITY'   THEN matching_dish_count END DESC,
            search_score DESC,
            is_open DESC,
            rating DESC,
            name ASC
    ),
    paged AS (
        SELECT * FROM ordered LIMIT v_limit OFFSET v_offset
    )
    SELECT
        (SELECT count(*)::INT FROM scored),
        coalesce((SELECT jsonb_agg(row_to_json(paged.*)) FROM paged), '[]'::jsonb)
    INTO v_total, v_items;

    RETURN jsonb_build_object(
        'total_count', coalesce(v_total, 0),
        'limit', v_limit,
        'offset', v_offset,
        'items', coalesce(v_items, '[]'::jsonb)
    );
END;
$$;

-- -----------------------------------------------------------------------------
-- SECTION 7: GROUPED AUTOCOMPLETE SUGGESTIONS RPC (`get_search_suggestions`)
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.get_search_suggestions(
    p_query TEXT DEFAULT '',
    p_limit INT  DEFAULT 12
)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_q         TEXT := public.normalize_search_query(p_query);
    v_per_group INT  := GREATEST(2, LEAST(coalesce(p_limit, 12) / 3, 8));
    v_dishes    JSONB;
    v_outlets   JSONB;
    v_cats      JSONB;
BEGIN
    IF char_length(v_q) = 0 THEN
        RETURN jsonb_build_object('dishes', '[]'::jsonb, 'outlets', '[]'::jsonb, 'categories', '[]'::jsonb);
    END IF;

    SELECT coalesce(jsonb_agg(row_to_json(d.*)), '[]'::jsonb) INTO v_dishes
    FROM (
        SELECT
            min(fi.id::text)          AS id,
            fi.name,
            min(fi.price)             AS min_price,
            bool_or(fi.is_veg)        AS is_veg,
            min(fi.image_url)         AS image_url,
            min(out.name)             AS sample_outlet_name,
            count(DISTINCT fi.outlet_id)::INT AS outlet_count
        FROM public.food_items fi
        JOIN public.outlets out ON out.id = fi.outlet_id
        WHERE fi.deleted_at IS NULL
          AND out.deleted_at IS NULL
          AND out.is_active = true
          AND fi.is_available = true
          AND (
              fi.name ILIKE '%' || v_q || '%'
              OR word_similarity(v_q, lower(fi.name)) >= 0.36
          )
        GROUP BY fi.name
        ORDER BY
            CASE WHEN lower(fi.name) LIKE v_q || '%' THEN 0 ELSE 1 END,
            count(DISTINCT fi.outlet_id) DESC,
            fi.name ASC
        LIMIT v_per_group
    ) d;

    SELECT coalesce(jsonb_agg(row_to_json(o.*)), '[]'::jsonb) INTO v_outlets
    FROM (
        SELECT
            out.id,
            out.name,
            out.is_open,
            out.rating,
            out.image_url
        FROM public.outlets out
        WHERE out.deleted_at IS NULL
          AND out.is_active = true
          AND (
              out.name ILIKE '%' || v_q || '%'
              OR word_similarity(v_q, lower(out.name)) >= 0.34
          )
        ORDER BY
            CASE WHEN lower(out.name) LIKE v_q || '%' THEN 0 ELSE 1 END,
            out.is_open DESC,
            out.rating DESC,
            out.name ASC
        LIMIT v_per_group
    ) o;

    SELECT coalesce(jsonb_agg(row_to_json(c.*)), '[]'::jsonb) INTO v_cats
    FROM (
        SELECT
            cat.id,
            cat.name,
            cat.emoji,
            count(fi.id)::INT AS dish_count
        FROM public.categories cat
        LEFT JOIN public.food_items fi
            ON fi.category_id = cat.id
           AND fi.deleted_at IS NULL
           AND fi.is_available = true
        WHERE upper(cat.name) NOT LIKE 'ZZ-SYNTH%'
          AND (
              cat.name ILIKE '%' || v_q || '%'
              OR word_similarity(v_q, lower(cat.name)) >= 0.36
          )
        GROUP BY cat.id, cat.name, cat.emoji
        HAVING count(fi.id) > 0
        ORDER BY count(fi.id) DESC, cat.name ASC
        LIMIT v_per_group
    ) c;

    RETURN jsonb_build_object(
        'dishes', coalesce(v_dishes, '[]'::jsonb),
        'outlets', coalesce(v_outlets, '[]'::jsonb),
        'categories', coalesce(v_cats, '[]'::jsonb)
    );
END;
$$;

-- -----------------------------------------------------------------------------
-- SECTION 8: REAL TRENDING SEARCHES & ANALYTICS LOGGING
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.get_trending_searches(
    p_days  INT DEFAULT 7,
    p_limit INT DEFAULT 8
)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT coalesce(jsonb_agg(row_to_json(t.*)), '[]'::jsonb)
    FROM (
        SELECT
            query_normalized AS query,
            count(*)::INT    AS search_count
        FROM public.search_events
        WHERE event_type = 'search_initiated'
          AND result_count > 0
          AND char_length(query_normalized) >= 2
          AND created_at >= now() - make_interval(days => GREATEST(1, LEAST(coalesce(p_days, 7), 30)))
        GROUP BY query_normalized
        HAVING count(*) >= 2
        ORDER BY count(*) DESC, max(created_at) DESC
        LIMIT GREATEST(1, LEAST(coalesce(p_limit, 8), 20))
    ) t;
$$;

CREATE OR REPLACE FUNCTION public.log_search_event(
    p_event_type           TEXT,
    p_query                TEXT,
    p_intent_type          TEXT DEFAULT NULL,
    p_active_tab           TEXT DEFAULT NULL,
    p_result_count         INT  DEFAULT 0,
    p_selected_entity_type TEXT DEFAULT NULL,
    p_selected_entity_id   UUID DEFAULT NULL,
    p_latency_ms           INT  DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_norm TEXT := left(public.normalize_search_query(p_query), 120);
BEGIN
    IF auth.uid() IS NULL THEN
        RETURN;
    END IF;

    IF p_event_type NOT IN (
        'search_initiated',
        'suggestion_selected',
        'tab_selected',
        'result_clicked',
        'add_to_cart',
        'zero_results'
    ) THEN
        RAISE EXCEPTION 'Invalid search event_type: %', p_event_type;
    END IF;

    INSERT INTO public.search_events (
        user_id,
        event_type,
        query_normalized,
        intent_type,
        active_tab,
        result_count,
        selected_entity_type,
        selected_entity_id,
        latency_ms
    ) VALUES (
        auth.uid(),
        p_event_type,
        v_norm,
        left(p_intent_type, 40),
        p_active_tab,
        GREATEST(0, coalesce(p_result_count, 0)),
        p_selected_entity_type,
        p_selected_entity_id,
        CASE WHEN p_latency_ms IS NULL THEN NULL ELSE GREATEST(0, p_latency_ms) END
    );
END;
$$;

REVOKE ALL ON FUNCTION public.normalize_search_query(TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.normalize_search_query(TEXT) TO authenticated, anon;

REVOKE ALL ON FUNCTION public.search_dishes_v2(TEXT, UUID, TEXT, BOOLEAN, DECIMAL, BOOLEAN, BOOLEAN, TEXT, INT, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_dishes_v2(TEXT, UUID, TEXT, BOOLEAN, DECIMAL, BOOLEAN, BOOLEAN, TEXT, INT, INT) TO authenticated, anon;

REVOKE ALL ON FUNCTION public.search_outlets_v2(TEXT, BOOLEAN, TEXT, DECIMAL, TEXT, INT, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_outlets_v2(TEXT, BOOLEAN, TEXT, DECIMAL, TEXT, INT, INT) TO authenticated, anon;

REVOKE ALL ON FUNCTION public.get_search_suggestions(TEXT, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_search_suggestions(TEXT, INT) TO authenticated, anon;

REVOKE ALL ON FUNCTION public.get_trending_searches(INT, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_trending_searches(INT, INT) TO authenticated, anon;

REVOKE ALL ON FUNCTION public.log_search_event(TEXT, TEXT, TEXT, TEXT, INT, TEXT, UUID, INT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.log_search_event(TEXT, TEXT, TEXT, TEXT, INT, TEXT, UUID, INT) TO authenticated;
