# Crave — Advanced Food Search, Discovery & Browsing Engine

> **Research, Architecture, Backend Migration Design & Native iOS Implementation Report**
> Repository: [Crave_IOS](file:///Users/rakshanadithyaa/Documents/Crave_IOS) | Branch: `feat/campus-street-market`

---

## 1. Phase 1 — Independent Product & Technical Research

### 1.1 Observations from Industry Systems (Swiggy & Zomato)

| Dimension | Zomato ("One Search", BPE & 100M+ QPS Infra) | Swiggy (Dish Search & Deep Learning Ranking) |
|---|---|---|
| **Entity Unification** | Moved from separate dish/restaurant pipelines to **"One Search"** multiplying Entities (Dish, Restaurant, Cuisine,Tag) × Intents (Explore, Direct Nav, Dietary/Price Constraints), surfacing `ALL | DISHES | RESTAURANTS` style views while retaining filters across tabs. | Strong separation between **Candidate Generation** (fast recall + transliteration/typo tolerance) and **Multi-Signal Ranking** (combining lexical score, item popularity, availability, and delivery/prep utility). |
| **Query Understanding** | Subword tokenization + NER-style span tagging to split compound queries (e.g., `"chicken biryani paradise"`) into `[dish: chicken biryani] + [outlet: paradise]`, plus conversational/attribute triggers (`"under 150"`, `"spicy"`). | Explicit handling of **Indian culinary transliterations** (`biryani` / `biriyani` / `briyani`, `paneer` / `panner`, `parotta` / `porotta`, `chaat` / `chat`, `dosa` / `dossa`) so phonetic spelling drift never produces 0 results. |
| **Autocomplete & Latency** | Instant grouped live autocomplete returning structured entities (dish + multi-outlet badge, outlet + status, cuisine) rather than plain text completions, with aggressive stale-request cancellation. | Low-latency autosuggest (~200ms debounce) with dish thumbnails and restaurant availability status so users avoid tapping sold-out items. |
| **Zero-Result Recovery** | Spelling "Did you mean?", partial constraint relaxation badges, and fallback popular cuisines/dishes. | Culinary alternative suggestions matching diet (`Veg` vs `Non-Veg`) rather than generic error pages. |

### 1.2 Patterns Adopted vs. Intentionally Omitted for Campus Scale

- **Live Campus Scale Reality:** Verified live against `yatbgxfjlnqpvrftjdmu.supabase.co` — **9 active SRM KTR outlets**, **61 clean categories** (+ 1 synthetic `ZZ-SYNTH` row), and **1,397 available `food_items`**.
- **Adopted for Crave:**
  1. **Unified 3-Mode Results (`ALL | DISHES | OUTLETS`)** preserving active query & filters across tabs.
  2. **Deterministic Rule + Metadata Query Understanding (`SearchQueryParser`)**: Splits combined dish + outlet queries (`"chicken biryani Java Green"`), extracts constraints (`under 150`, `veg`, `non veg`, `available now`, `bestseller`), maps Indian food transliterations/synonyms, and resolves exploratory campus phrases (`"something spicy"`, `"quick snacks"`, `"something sweet"`, `"healthy lunch"`, `"late night"`, `"cold drinks"`) with **zero mandatory LLM latency or cost**.
  3. **Weighted Multi-Signal Scoring (`SearchRankingEngine`)** where exact lexical relevance cannot be drowned out by raw popularity.
  4. **PostgreSQL + `pg_trgm` + Weighted Full-Text Search + Privacy-Conscious Telemetry (`019_advanced_search_engine.sql`)** paired with a **Dual-Path Client Snapshot Engine** (`SupabaseSearchRepository`) so the app delivers full intelligence **immediately** even before migration `019` is approved/applied to production.
- **Intentionally Omitted (Overkill for 9 Outlets / 1,397 Dishes):**
  - Separate managed ElasticSearch / OpenSearch / Vespa clusters or external GPU neural embedding microservices (would add network hops, ops cost, and cold-start latency that exceed PostgreSQL/local-cache sub-millisecond execution at < 5,000 campus dishes).
  - Unauthenticated or fabricated "Trending Searches" — trending terms are surfaced **only** from real `search_events` telemetry (`COUNT >= 2`).

---

## 2. Phase 2 — Existing Codebase & Live Backend Audit

Auditing [004_catalogue_harden.sql](file:///Users/rakshanadithyaa/Documents/Crave_IOS/supabase/migrations/004_catalogue_harden.sql), [SupabaseFoodRepository.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Core/App/SupabaseFoodRepository.swift), [SearchViewModel.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Feature/Student/Home/SearchViewModel.swift), and the live Supabase endpoint revealed **four critical gaps**:

1. **Literal `ILIKE` Misses Spelling Variants & Outlets:** Live `POST /rest/v1/rpc/search_food` returned **0 rows** for `"biriyani"`, `"chicken biryani Java Green"`, `"paneer under 150"`, `"something spicy"`, `"evergreen"`, `"veg snacks"`, `"dossa"`, and `"non veg roll"` (8 of 10 benchmark queries).
2. **`ORDER BY` Placement Bug on `jsonb_agg`:** In `004_catalogue_harden.sql` lines 348–354, `ORDER BY` sits outside `jsonb_agg(...)`, leaving the JSON array in storage/join scan order rather than sorting dishes inside the returned JSON payload.
3. **Silent PostgREST 1,000-Row Catalog Truncation (Fixed):** Live `Prefer: count=exact` GET on `food_items?is_available=eq.true` returned `0-0/1397`, proving PostgREST's 1,000-row default response cap silently truncated `SupabaseFoodRepository.getAllFood()` by **397 real dishes (28% of the menu)**. Fixed in [SupabaseFoodRepository.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Core/App/SupabaseFoodRepository.swift#L143-L176) using deterministic `.range(from:to:)` pagination.
4. **No Grouped Autocomplete, Outlet Search, Recent History, or Analytics:** The old [SearchView.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Feature/Student/Home/SearchView.swift) used a bare `.searchable` list with an empty idle screen and no outlet comparison or spell recovery.

---

## 3. Architecture & Data Flow

```mermaid
flowchart TD
    UI["SwiftUI Surfaces (SearchView + ExploreView)"] --> VM["UnifiedSearchViewModel (220ms autocomplete / 280ms search debounce + gen guards)"]
    VM --> REPO["SupabaseSearchRepository (Dual-Path + 120s Single-Flight Snapshot Cache)"]
    REPO --> PARSER["SearchQueryParser (Normalize, Synonyms, Constraints, Outlet/Cuisine/Vibe Intents)"]
    REPO --> RANK["SearchRankingEngine (Weighted Dish/Outlet Scorer, Grouped Suggestions, Did-You-Mean)"]
    REPO -->|Catalog + Auth| LIVE["Live Supabase Tables (1,397 dishes, 9 outlets, 61 categories, orders)"]
    REPO -.->|Optional when 019 applied| RPC019["019 PostgreSQL RPCs (search_dishes_v2, search_outlets_v2, get_search_suggestions, get_trending_searches, log_search_event)"]
    VM --> RECENT["RecentSearchStore (Local UserDefaults, max 10, clearable)"]
    VM -->|Telemetry| ANALYTICS["Privacy-Conscious SearchAnalyticsEvent"]
```

---

## 4. Ranking Formula & Weights

Configured in [SearchRankingEngine.swift](file:///Users/rakshanadithyaa/Documents/Crave_IOS/Crave_IOS/Core/Search/SearchRankingEngine.swift):

| Entity | Signal | Default Weight | Guardrail |
|---|---|---|---|
| **Dish** | Exact canonical match (`"chicken biryani"`) | `45.0` | Strictly outranks partial popular hits (`"Chicken 65 Biryani"`). |
| **Dish** | Prefix match | `28.0` | Prefix hits always rank ahead of infix/fuzzy hits. |
| **Dish** | Token/partial/synonym match | `22.0` | Matches multi-word AND tokens + transliterations. |
| **Dish** | Fuzzy / Damerau-Levenshtein / trigram | `14.0` | Edit distance ≤ 1 (short) or ≤ 2 (6+ chars); trigram ≥ 0.34. |
| **Dish** | Availability & Open Outlet (`isAvailable && isOpen`) | `12.0` | Closed outlets receive `35%` weight so open stalls lead. |
| **Dish** | Popular / Recommended / Rating | `9.0` + `3.0` + `≤6.0` | Capped at `18.0` max so popularity never overrides exact text match. |
| **Dish** | Outlet / Category / Exploratory match | `12.0` / `10.0` / `≤20.0` | Boosts `"Java Green"` or `"spicy"` keywords cleanly. |
| **Outlet** | Exact stall name / Prefix / Partial / Fuzzy | `48.0` / `32.0` / `24.0` / `18.0` | Supports zone aliases (`"Java Green"` -> Evergreen). |
| **Outlet** | Open status boost | `24.0` | Open stalls beat closed stalls when dishes match. |
| **Outlet** | Matching available dish count | `min(count * 2.5, 14.0)` | Surfaces outlets with broader matching menus. |

---

## 5. Backend Migration Design ([019_advanced_search_engine.sql](file:///Users/rakshanadithyaa/Documents/Crave_IOS/supabase/migrations/019_advanced_search_engine.sql))

> **Deployment Status:** Version-controlled draft only — **NOT applied to live production Supabase** without explicit user approval.

- **Extensions & Indexes:** `pg_trgm`, `idx_food_items_description_trgm`, `idx_food_items_fts` (`to_tsvector('simple', ...)`), `idx_outlets_name_trgm`, `idx_outlets_description_trgm`, `idx_categories_name_trgm`, `idx_food_items_available_price`, `idx_food_items_available_veg_popular`.
- **Tables & RLS:**
  - `public.search_synonyms`: seeded idempotently with 34 Indian food transliterations; public read (`SELECT USING (true)`), admin-only write (`is_admin()`).
  - `public.search_events`: stores normalized search analytics (`search_initiated`, `suggestion_selected`, `tab_selected`, `result_clicked`, `add_to_cart`, `zero_results`), strict `CHECK` constraints, `INSERT` scoped to `auth.uid()`, `SELECT` scoped strictly to `is_admin() OR user_id = auth.uid()`.
- **RPCs (`STABLE`, `SECURITY DEFINER`, `SET search_path = public`):** `normalize_search_query`, `search_dishes_v2` (fixes outer `ORDER BY` bug with ordered CTE + `LIMIT/OFFSET` pagination), `search_outlets_v2`, `get_search_suggestions`, `get_trending_searches`, `log_search_event`. Full validation queries and rollback SQL are included in the migration header.

---

## 6. Verification & Benchmark Evidence

### 6.1 Live Read-Only Query Recall & Latency Benchmark (`[LIVE READ-ONLY PROBE]`)

Measured against live `yatbgxfjlnqpvrftjdmu.supabase.co` (**9 active outlets**, **61 clean categories**, **1,397 available `food_items`** across two paginated GET calls `range=0-999` 600.1ms + `range=1000-1999` 1029.9ms):

| Campus Test Query | Legacy `search_food` RPC (Rows / Latency) | New Search Engine Matches (Dishes / Outlets / Warm Eval) |
|---|---|---|
| `"biryani"` | 52 rows (218.8ms) | **52 dishes, 2 outlets** (0.19ms warm) |
| `"biriyani"` | **0 rows** (108.3ms) | **52 dishes**, 0 outlets (0.23ms warm) |
| `"chicken biryani Java Green"` | **0 rows** (210.2ms) | **19 dishes, 2 outlets** (0.16ms warm) |
| `"paneer under 150"` | **0 rows** (457.8ms) | **170 dishes**, 0 outlets (0.17ms warm) |
| `"something spicy"` | **0 rows** (511.6ms) | **339 dishes**, 0 outlets (2.91ms warm) |
| `"evergreen"` | **0 rows** (216.2ms) | **385 dishes, 2 outlets** (0.14ms warm) |
| `"veg snacks"` | **0 rows** (182.7ms) | **363 dishes**, 0 outlets (1.63ms warm) |
| `"cold coffee"` | 3 rows (198.5ms) | **3 dishes**, 0 outlets (0.19ms warm) |
| `"dossa"` | **0 rows** (181.3ms) | **32 dishes**, 0 outlets (0.21ms warm) |
| `"non veg roll"` | **0 rows** (257.2ms) | **131 dishes**, 0 outlets (0.09ms warm) |

### 6.2 Simulator & Unit Test Verification (`[SIMULATOR]`)

- Target Device: `iPhone 17 Pro` Simulator (`45A8454C-58A1-48B3-A8AB-A74F06E8F787`, iOS 26.5).
- `xcodebuild test -only-testing:Crave_IOSTests`: **207 tests executed, 0 failures, 0 Swift compiler warnings** (`TEST SUCCEEDED`, `3.933s` test execution), covering all existing suites (`SearchViewModel`, Cart, Orders, Checkout, Delivery Mode, Vendor Rules, Reviews, Migrations) plus `SearchQueryParserTests`, `SearchRankingEngineTests`, and `UnifiedSearchViewModelTests`.
- Real physical iPhone device validation: **Not run** (`[REAL DEVICE]` untested in this workspace).
