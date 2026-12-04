-- =============================================================================
-- 018_canonical_dish_photos_DRAFT.sql
-- STATUS: DRAFT BACKFILL SCRIPT — DO NOT APPLY WITHOUT EXPLICIT APPROVAL
--
-- 1. WHY REQUIRED:
--    Crave iOS bundles all 34 canonical dish photographs locally in
--    `Assets.xcassets/FoodPhotos/` so every one of the 1,397 dishes renders an
--    accurate photo immediately (including shared dishes across different
--    outlets). For Android/Web parity once the 34 JPEGs are uploaded to the
--    Supabase Storage public bucket `food-images`, this optional migration
--    provides a deterministic Postgres resolver and non-destructive backfill
--    for `public.food_items.image_url WHERE image_url IS NULL`.
--
-- 2. HOW IT WORKS:
--    - Matches word-boundary tokens on `name` first, then `category` name.
--    - Enforces `is_veg = true` safety so veg dishes never receive meat photos.
--    - Uses the same canonical `<asset>.jpg` filename for identical dishes across
--      all campus outlets (zero duplicate image uploads).
--    - Non-destructive: only updates rows where `image_url IS NULL OR image_url = ''`.
--
-- 3. PREREQUISITE BEFORE RUNNING:
--    Upload the 34 JPEGs from `Crave_IOS/Assets.xcassets/FoodPhotos/*.imageset/*.jpg`
--    to Supabase Storage bucket `food-images` at root (`food-images/<asset>.jpg`).
--
-- 4. ROLLBACK SQL:
--    UPDATE public.food_items
--    SET image_url = NULL
--    WHERE image_url LIKE 'https://yatbgxfjlnqpvrftjdmu.supabase.co/storage/v1/object/public/food-images/food_%';
--    DROP FUNCTION IF EXISTS public.resolve_canonical_dish_photo(TEXT, TEXT, BOOLEAN);
--    DROP FUNCTION IF EXISTS public._match_dish_photo_tokens(TEXT[], BOOLEAN);
-- =============================================================================

CREATE OR REPLACE FUNCTION public._match_dish_photo_tokens(
    t TEXT[],
    p_is_veg BOOLEAN
) RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_veg BOOLEAN := COALESCE(p_is_veg, true);
BEGIN
    IF t IS NULL OR cardinality(t) = 0 THEN RETURN NULL; END IF;

    IF t && ARRAY['mojito', 'curacao'] THEN RETURN 'food_lime_mojito'; END IF;
    IF t && ARRAY['lime', 'lemon', 'soda', 'sarbath', 'nannari', 'jaljeera', 'mint', 'ice']
       AND NOT (t && ARRAY['chicken', 'rice', 'biryani', 'parotta', 'noodles']) THEN
        RETURN 'food_lime_mojito';
    END IF;
    IF t && ARRAY['coffee', 'espresso', 'cappuccino', 'mocha', 'oreo', 'kitkat', 'brownie', 'chocolate', 'choco', 'nutella', 'bourbon', 'boost', 'horlicks', 'milo', 'belgian', 'chocolava'] THEN
        RETURN 'food_cold_coffee';
    END IF;
    IF t && ARRAY['lassi', 'buttermilk', 'chaas', 'milkshake', 'shake', 'smoothie', 'falooda', 'jigarthanda', 'rose', 'badam', 'elaneer', 'sharjah', 'sundae', 'vanilla', 'butterscotch', 'strawberry', 'blueberry', 'blackcurrant', 'pista', 'avocado', 'fig', 'dates', 'angeer', 'cold'] THEN
        RETURN 'food_fruit_shake';
    END IF;
    IF t && ARRAY['juice', 'abc', 'beetroot', 'pomegranate', 'watermelon', 'apple', 'grape', 'grapes', 'carrot', 'cranberry', 'guava', 'orange', 'mosambi', 'pineapple', 'mango', 'papaya', 'muskmelon', 'kiwi', 'banana', 'booster']
       AND NOT (t && ARRAY['roll', 'chicken', 'paneer', 'masala', 'curry']) THEN
        RETURN 'food_fresh_juice';
    END IF;
    IF t && ARRAY['biryani', 'biriyani', 'pulao', 'pulav', 'khushka', 'kushka'] THEN
        IF NOT v_veg AND ('egg' = ANY(t)) AND NOT (t && ARRAY['chicken', 'mutton']) THEN
            RETURN 'food_egg_biryani';
        END IF;
        RETURN CASE WHEN v_veg THEN 'food_veg_biryani' ELSE 'food_chicken_biryani' END;
    END IF;
    IF t && ARRAY['shawarma', 'kubos', 'kuboos'] THEN
        RETURN CASE WHEN v_veg THEN 'food_paneer_roll' ELSE 'food_chicken_shawarma' END;
    END IF;
    IF t && ARRAY['roll', 'rolls', 'wrap', 'wraps', 'frankie', 'kathi'] THEN
        IF NOT v_veg THEN RETURN 'food_chicken_roll'; END IF;
        IF t && ARRAY['paneer', 'panner', 'cheese', 'malai'] THEN RETURN 'food_paneer_roll'; END IF;
        RETURN 'food_veg_roll';
    END IF;
    IF t && ARRAY['dosa', 'dosai', 'uttapam', 'uthappam', 'idli', 'idly', 'vada', 'pongal', 'pesarattu'] THEN
        IF t && ARRAY['cheese', 'paneer', 'panner', 'pizza', 'schezwan', 'ghee', 'roast', 'mysore', 'butter', 'podimas'] THEN
            RETURN 'food_cheese_dosa';
        END IF;
        RETURN 'food_masala_dosa';
    END IF;
    IF t && ARRAY['momo', 'momos'] THEN RETURN 'food_momos'; END IF;
    IF t && ARRAY['burger', 'burgers'] THEN RETURN 'food_burger'; END IF;
    IF t && ARRAY['pav', 'bhaji', 'vadapav', 'dabeli'] THEN RETURN 'food_pav_bhaji'; END IF;
    IF t && ARRAY['sandwich', 'sandwiches', 'club', 'toast'] AND NOT (t && ARRAY['omelette', 'omelet']) THEN
        RETURN 'food_grilled_sandwich';
    END IF;
    IF t && ARRAY['maggi', 'maggie'] THEN RETURN 'food_masala_maggi'; END IF;
    IF t && ARRAY['omelette', 'omelet', 'bhurji', 'halfboil', 'kalaki', 'egg', 'boil', 'boiled']
       AND NOT (t && ARRAY['biryani', 'rice', 'noodles', 'pasta', 'curry', 'gravy', 'roll']) THEN
        IF t && ARRAY['masala', 'curry', 'gravy'] AND NOT (t && ARRAY['omelette', 'omelet', 'bread']) THEN
            RETURN 'food_egg_curry';
        END IF;
        RETURN CASE WHEN v_veg THEN 'food_grilled_sandwich' ELSE 'food_bread_omelette' END;
    END IF;
    IF t && ARRAY['chaat', 'chat', 'puri', 'bhel', 'sev', 'papdi', 'samosa', 'kachori', 'tikki', 'fries', 'nuggets', 'smiles'] THEN
        RETURN 'food_chaat_snacks';
    END IF;
    IF t && ARRAY['fried'] AND ('rice' = ANY(t)) THEN RETURN 'food_fried_rice'; END IF;
    IF t && ARRAY['rice', 'pulao', 'pulav'] AND NOT (t && ARRAY['biryani', 'curry', 'gravy']) THEN RETURN 'food_fried_rice'; END IF;
    IF t && ARRAY['noodle', 'noodles', 'hakka', 'chowmein'] THEN RETURN 'food_hakka_noodles'; END IF;
    IF t && ARRAY['pasta', 'penne', 'mac', 'spaghetti', 'alfredo', 'arrabiata', 'corn'] THEN RETURN 'food_pasta'; END IF;
    IF t && ARRAY['parotta', 'porotta', 'kothu', 'ceylon', 'veecha'] THEN RETURN 'food_parotta'; END IF;
    IF t && ARRAY['paratha', 'parathas'] THEN RETURN 'food_stuffed_paratha'; END IF;
    IF t && ARRAY['naan', 'roti', 'chapati', 'chapathi', 'chapaathi', 'kulcha', 'phulka', 'pulka'] THEN RETURN 'food_garlic_naan'; END IF;
    IF t && ARRAY['tandoori', 'tikka', 'kabab', 'kebab', 'alfaham', 'faham', 'grill', 'bbq', 'barbeque', 'haryali', 'hariyali'] THEN
        RETURN CASE WHEN v_veg THEN 'food_paneer_tikka' ELSE 'food_tandoori_chicken' END;
    END IF;
    IF t && ARRAY['65', 'manchurian', 'lollipop', 'lolipop', 'wings', 'popcorn', 'drumstick', 'pepper', 'dragon', 'chilli', 'chilly', 'schezwan', 'crispy', 'honey', 'starter', 'chinese', 'babycorn'] THEN
        RETURN CASE WHEN v_veg THEN 'food_gobi_manchurian' ELSE 'food_chilli_chicken' END;
    END IF;
    IF t && ARRAY['dal', 'dhal', 'tadka'] THEN RETURN 'food_dal_tadka'; END IF;
    IF NOT v_veg AND ('egg' = ANY(t)) THEN RETURN 'food_egg_curry'; END IF;
    IF v_veg AND (t && ARRAY['paneer', 'panner', 'palak', 'mushroom', 'gobi', 'aloo', 'chana', 'channa', 'rajma', 'peas', 'mutter', 'veg', 'korma', 'kadai', 'bhindi']) THEN
        RETURN 'food_paneer_butter_masala';
    END IF;
    IF t && ARRAY['butter', 'masala', 'gravy', 'curry', 'chettinad', 'chettinadu', 'kadai', 'korma', 'tikka', 'rogan', 'varuval', 'bhartha', 'chicken', 'mutton', 'fish', 'prawn'] THEN
        RETURN CASE WHEN v_veg THEN 'food_paneer_butter_masala' ELSE 'food_butter_chicken' END;
    END IF;
    IF t && ARRAY['delight', 'treats', 'variety', 'combo'] THEN
        RETURN CASE WHEN v_veg THEN 'food_paneer_butter_masala' ELSE 'food_butter_chicken' END;
    END IF;
    IF t && ARRAY['beverage', 'tea', 'chai'] THEN RETURN 'food_cold_coffee'; END IF;
    RETURN NULL;
END $$;

CREATE OR REPLACE FUNCTION public.resolve_canonical_dish_photo(
    p_name TEXT,
    p_category TEXT,
    p_is_veg BOOLEAN
) RETURNS TEXT
LANGUAGE plpgsql IMMUTABLE AS $$
DECLARE
    v_tokens TEXT[];
    v_cat_tokens TEXT[];
    v_asset TEXT;
    v_veg BOOLEAN := COALESCE(p_is_veg, true);
BEGIN
    v_tokens := array_remove(regexp_split_to_array(lower(COALESCE(p_name, '')), '[^a-z0-9]+'), '');
    v_cat_tokens := array_remove(regexp_split_to_array(lower(COALESCE(p_category, '')), '[^a-z0-9]+'), '');
    v_asset := COALESCE(
        public._match_dish_photo_tokens(v_tokens, v_veg),
        public._match_dish_photo_tokens(v_cat_tokens, v_veg),
        CASE WHEN v_veg THEN 'food_paneer_butter_masala' ELSE 'food_butter_chicken' END
    );
    RETURN v_asset || '.jpg';
END $$;

-- Non-destructive backfill (uncomment once files exist in `food-images` bucket):
-- UPDATE public.food_items fi
-- SET image_url = 'https://yatbgxfjlnqpvrftjdmu.supabase.co/storage/v1/object/public/food-images/'
--     || public.resolve_canonical_dish_photo(fi.name, c.name, fi.is_veg)
-- FROM public.categories c
-- WHERE fi.category_id = c.id
--   AND (fi.image_url IS NULL OR btrim(fi.image_url) = '');
