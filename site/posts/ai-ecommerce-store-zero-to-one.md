Title: Building an AI-Powered E-Commerce Store from Zero to One
Date: 2026-05-28
Tags: django, react, vite, gemini, ai, e-commerce, docker, mermaid, rest, portfolio, smartshop
Description: An end-to-end walkthrough of SmartShop - a Django REST + React + Google Gemini storefront with personalised recommendations, semantic search, and an in-app shopping assistant. Architecture, models, auth, the recommendation cascade, smart search, Docker, and a clean public release.
Published: false

---

This post is the full journey of **SmartShop**, our reference storefront. Everything you read about here lives in the public repo [gitlab.com/nurazhar/lithan_smartshop](https://nurazhar.com/). Code, branches, configs, demo screenshots, and a one-liner to bring the whole stack up.

> Goal of the post: by the end, you should be able to fork the repo, paste a Gemini key, and demo the entire flow to a stakeholder in under a minute.

---

## Diagram 1 - What SmartShop actually is


```mermaid
flowchart TD
  n0["Django REST API<br/><small>port 8000</small>"]
  n1["Google Gemini<br/><small>gemini-1.5-flash / 2.0 / pro / gemma fallback</small>"]
  n2["(/media/product_images)"]
  n3["(SQLite<br/><small>users + products + orders)</small>"]
  n4["React + Vite SPA<br/><small>port 5173</small>"]
  n5["Shopper"]
```

Two services, one persistent volume for media, an optional AI leg. Everything else is convention.

## Diagram 1a - Complete request lifecycle


```mermaid
sequenceDiagram
  participant p0
  participant p1
  participant p2
  participant p3
  participant p4
  participant p5
  p0->>p1: GET /
  p1->>p0: index.html + assets {
  p1->>p2: GET /api/products/
  p2->>p3: SELECT * FROM smartshop_product
  p3->>p2: product rows {
  p2->>p1: JSON {
  p1->>p0: render catalogue cards {
  p0->>p1: click Buy (authenticated)
  p1->>p2: POST /api/buy/ { product_id }
  p2->>p3: INSERT purchase_order
  p2->>p3: SELECT orders WHERE user_id = ...
  p3->>p2: order history {
  p2->>p4: read GEMINI_API_KEY
  p4->>p2: key or None {
  p2->>p5: generate_content(prompt)
  p5->>p2: AI comma-separated product names {
  p2->>p1: { AIrecommend, AllProducts, method } {
  p1->>p0: show recommendations + method badge {
```

This is the loop that runs from cold start to a personalised recommendation in under a second.

## Diagram 1b - System trust boundaries


```mermaid
flowchart TD
  n0["Django REST"]
  n1["(SQLite)"]
  n2["settings.json"]
  n3["React SPA"]
  n4["Google Gemini"]
  n5["Internet"]
  n6["Docker host :5173/:8000"]
  n7["localStorage"]
```

Trust is explicit: the frontend never sees the API key, the backend never trusts a client-supplied `user_id`, and the LLM is strictly optional.

---

## 1. Starting from zero

When you sit down to build a "real-feeling" storefront in 2026, the temptation is to spin up five managed services and a CI pipeline before writing a single model. The discipline of this project is the opposite: **keep the dependency surface to things that run on a developer laptop with zero accounts**.

Our "must-haves" list, ranked by what hurts when it's missing:

- an HTTP API that holds users, products and orders
- a web UI that's fast on first paint and looks intentional
- an AI story that's _honest_ - present when it works, gracefully absent when it doesn't
- one command to bring the whole stack up (`docker compose up --build`)
- one command to reset the demo state for the next stakeholder

Anything that ate more than a day of yak-shaving was a candidate to defer.

## Diagram 2 - The minimum viable stack


```mermaid
flowchart TD
  n0["Python 3.12 + Django 6"]
  n1["SQLite"]
  n2["Node 20 + Vite 5"]
  n3["React 18 SPA"]
  n4["Google Gemini SDK"]
  n5["localhost:5173"]
  n6["localhost:8000"]
```

Two runtimes, three pinned dependencies, one optional AI leg. We add Postgres, Redis, a queue, or a managed object store only when the SQLite boundary starts to hurt.

---

## 2. Stack choice and architecture trade-offs

### Why Django REST over FastAPI

Boring-on-purpose wins here. DRF ships with token auth, an ORM, a migrations engine, a permissions layer, browsable API, and a serialiser abstraction. For a demo with nine endpoints, **that's the entire backend library**. FastAPI is excellent when you need async streaming and 10k req/s; we don't, and we'd be writing the auth scaffolding ourselves if we used it.

### Why Vite + React over Next.js

A static SPA is the right fit when the only data source is JSON over HTTP, and when SSR/SEO doesn't matter for the use case (an authenticated dashboard demo). Vite gives us a 200 ms dev-loop on a 50-file React app; Next.js would have asked us to model routing, layouts, and edge caching we don't need.

### Why SQLite (deliberately)

For a portfolio/demo, SQLite means: zero config, single file you can `rm` and reseed, full Django ORM semantics, and instant cold start in Docker. The day we need concurrent writes, we promote to Postgres behind the same `DATABASES` setting.

## Diagram 3 - The physical layout


```mermaid
flowchart TD
  n0["./backend volume<br/><small>(avoids baked-in container)</small>"]
  n1["docker compose"]
  n2["backend service<br/><small>python:3.12-slim + Django 8000:8000</small>"]
  n3["frontend service<br/><small>node:20-alpine + Vite 5173:5173</small>"]
```

A bind mount on `backend/` is intentional - it lets us edit models and see them without rebuilding. Production would inject the image instead.

> **Note (added post-audit):** the `docker-compose.yml` for the published repo now wires every required env into the backend container: `DJANGO_SECRET_KEY` is declared required (the service refuses to start if it is unset, via `${VAR:?...}` syntax), and `DJANGO_DEBUG`, `DJANGO_ALLOWED_HOSTS`, `DJANGO_CORS_ALLOWED_ORIGINS`, `GEMINI_API_KEY`, `OPEN_API_KEY`, `DJANGO_ADMIN_RESET_TOKEN`, `DJANGO_SETTINGS_JSON`, throttle rates, and reseed-path overrides are all routed. The previously-quiet docker fallback to a hardcoded dev `SECRET_KEY` is gone.

---

## 3. Backend foundation - scaffolding the shop

### Models in five lines

The data model is two tables, both pragmatic. No soft-delete columns, no audit trails, no `created_by`/`updated_by`. The demo lives or dies on visibility, not forensic evidence.

**`backend/smartshop/models.py`**

- `SmartShopProduct`: `name`, `category`, `price`, `image` (ImageField, nullable).
- `SmartShopPurchaseOrder`: FK to `User`, FK to `SmartShopProduct`, `quantity`, `purchase_date` (auto).

That's the entire schema.

## Diagram 4 - Entity-relationship


```mermaid
flowchart TD
  n0["PRODUCT"]
  n1["USER"]
  n2["PURCHASE_ORDER"]
  n1 --> n2
  n0 --> n2
```

One user, many purchase orders. One product, many purchase orders. The recommender reads order history per user; the recommend endpoint takes `user_id` as a path parameter.

### URLs and views - the API surface

**`backend/smartshop/urls.py`**

- `POST /api/register/` -> `register_user`
- `POST /api/login/` -> `login_user`
- `POST /api/buy/` -> `purchase_product`
- `GET /api/products/` -> `list_products`
- `GET /api/recommend/<user_id>/` -> `recommend_products`
- `GET /api/search/?q=...` -> `smart_search`






- `POST /api/chatbot/` -> `chatbot_assist`
- `POST /api/products/<pk>/ai-details/` -> `product_ai_details`
- `POST /api/reseed/` -> `reseed_db` (admin demo button)
- `GET|POST /api/settings/` -> `manage_settings` (Gemini/OpenAI key store)

## Diagram 5 - API controller map


```mermaid
flowchart TD
  n0["UrlRouter"]
  n1["Views"]
  n2["+ recommend_products(req, …"]
  n3["+ product_ai_details(req, …"]
```

Function-based views on purpose. CBVs shine when you reuse mixins; we don't.

### Auth in two endpoints

`register_user` and `login_user` are the only authentication endpoints. Both create/return DRF authtoken tokens. The frontend stores the token in component state (we deliberately accept the demo-grade trade-off - in production we'd promote to httpOnly cookies + same-site strict).

> **Note (added post-audit):** the `/api/buy/` endpoint originally looked up the buyer from a `user_id` field in the request body - a textbook IDOR pattern. It is now `IsAuthenticated` and uses only `request.user`; any client-supplied `user_id` is ignored. Quantity is validated as a positive integer in the `[1, 1000]` range, and unhandled errors no longer leak `str(e)` to the response body.

## Diagram 6 - Registration sequence


```mermaid
flowchart TD
  n0["D2 diagram"]
```

The login endpoint is identical except it calls `authenticate()` instead.

## Diagram 6a - Purchase-to-recommendation causal chain


```mermaid
flowchart TD
  n0["PurchaseOrder row<br/><small>user_id + product_id + qty + timestamp</small>"]
  n1["Fetch last 5<br/><small>orders for user</small>"]
  n2["Category frequency map"]
  n3["Build Gemini prompt<br/><small>or category-only fallback</small>"]
  n4["Parse AI output<br/><small>difflib.get_close_matches</small>"]
  n5["Return AIrecommend<br/><small>with method label</small>"]
  n0 --> n1
  n1 --> n2
  n2 --> n3
  n3 --> n4
  n4 --> n5
```

Every Buy mutates the recommendation surface for exactly one user. No fan-out, no cron, no cache invalidation - the query is cheap enough to run on demand.

---

## 4. Frontend - React + Vite UI shell

A 600-line `App.jsx` covers the entire demo UI. Three reasons we resisted splitting it into `Catalog.jsx`, `Cart.jsx`, `Login.jsx`, ... :

1. The cognitive load of jumping across six files for a beginner reader is real.
2. State is genuinely shared (the current user token affects header, cart, recommender all at once).
3. A portfolio reader can land on `App.jsx` and follow the entire user journey top-to-bottom.

In a real app this would split into routes (`/login`, `/catalog/:productId`, `/cart`). For the demo, single-file wins.

### Glue: a small state bag

The React side carries four top-level states:

- `user` - `{ token, username, email, user_id }` or `null`
- `passwordInput`, `geminiApiKeyInput` - form inputs (cleared on submit)
- `geminiConfigured` - computed flag returned by the backend settings endpoint
- `cart`, `recommendMethod`, `purchases` - domain state for the dashboard

## Diagram 7 - Frontend state lifecycle


```mermaid
flowchart TD
  n0["initial"]
  n1["GuestBrowse"]
  n2["LoggingIn"]
  n3["Authenticated"]
  n4["ConfiguringAI"]
  n5["Shopping"]
```

The state machine helps when reading `App.jsx` - every conditional render maps to one of these nodes.

### Glassmorphism without a design system

The look - frosted header, soft shadows, animated buttons - is six CSS custom properties plus a `@keyframes` rule. We add nothing to the bundle for it. Two lessons:

- a coherent _style_ system doesn't need to be a system; it can be six CSS variables and discipline
- a portfolio UI is judged on first 3 seconds; glassmorphism earns that attention cheaply

---

## 5. Integrating AI - hooking up Gemini

### The reason we picked Gemini (and not the other big three)

Free tier, fast `flash` variant, and a generous multimodality opening for a future image-features demo. The kicker, though, is the **model family list** we wire in `views.py`:

```python
# Indicative ordering; per-view lists differ in views.py.
models_to_try = ["gemini-1.5-flash", "gemini-2.0-flash", "gemini-flash-latest",
                 "gemini-1.5-pro",
                 "gemma-2-27b-it", "gemma-2-9b-it"]
```

When a quota error hits one model, we walk the list. The UI shows whichever model answered (or "rule_fallback" if none did). That's both **a graceful degradation pattern** and **a fidelity signal** - the user sees the truth, not "AI dust".

### Where the key lives

Two places, both deliberate:

1. **`.env` on the backend** - read by Django at startup. Kept for boot-time configuration.
2. **In-app admin bar** - lets the demo speaker add a key _at runtime_ without restarting the Docker container. The backend persists the in-app input to a runtime settings file.

## Diagram 8 - Secure API key storage flow


```mermaid
sequenceDiagram
  participant p0
  participant p1
  participant p2
  participant p3
  p0->>p1: paste Gemini key in \Keys Needed\ pill
  p1->>p2: POST /api/settings/ { gemini_api_key }
  p2->>p3: write settings.json
  p3->>p2: ok {
  p2->>p1: 200 { gemini_api_key_configured: true …
  p0->>p1: click Buy
  p1->>p2: GET /api/recommend/{uid}/
  p2->>p3: read settings.json
  p2->>p1: results + Method=geminiflash-latest {
```

The "red dot -> green dot" UI pill is intentional feedback. The user trusts the toggle more than a console log.

## Diagram 8a - API key precedence and fallback chain


```mermaid
flowchart TD
  n0["View needs Gemini key"]
  n1["GenerativeModel<br/><small>(api_key = value)</small>"]
  n2["Rotate to next model"]
  n3["No key = offline mode"]
  n4["Return AIrecommend + method"]
  n5["rule_fallback:<br/><small>Counter(purchased_categories) .most_common(1)</small>"]
  n6["Try models in order:<br/><small>1. gemini-1.5-flash 2. gemini-2.0-flash 3. ge…</small>"]
  n7["Use env value<br/><small>(Docker / startup)</small>"]
  n8["Use runtime value<br/><small>(admin pasted in-app)</small>"]
  n9["Process<br/><small>.env</small>"]
  n10["settings.json<br/><small>(runtime file)</small>"]
  n11["Success?"]
```

This precedence chain means the demo never hard-fails on quota: the speaker can keep clicking Buy even when Google returns 429.

---

## 6. The recommendation engine - the cascade

The point of an LLM-shaped recommender is that it can read **intent** from a query, not just categories. We solve it as a cascade.

### Path A - catalog rules (offline-safe)

Look at the user's most-recent purchase, find products in the same `category` that they haven't bought yet, top up with popular items. Cheap, deterministic, fast. **Always available.**

### Path B - Gemini assists (online-only)

Render a strict prompt:

> "Here are the user's last purchases. Here is the candidate catalog. Return a comma-separated list of product NAMES that complement the user's owned items."

Then we post-process: `difflib.get_close_matches(ai_name, real_names)` to map any hallucinated name back to a real DB row. This is critical - LLMs hallucinate product names. Mapping them back is the second half of the integration.

## Diagram 9 - The recommendation cascade


```mermaid
flowchart TD
  n0["genai.GenerativeModel(...)"]
  n1["Same-category candidates<br/><small>(exclude already bought)</small>"]
  n2["Popular items fallback"]
  n3["Fetch user's purchase hist…"]
  n4["difflib.get_close_matches<br/><small>cutoff=0.5 against real product names</small>"]
  n5["Mix AI hits + category hits"]
  n6["Parse comma-separated names"]
  n7["Build strict prompt: retur…"]
  n8["Rotate to next model in ch…"]
  n9["Return category hits"]
  n10["Out"]
  n11["yes"]
```

`method` is the UI fidelity bit. It returns `gemini (gemini-1.5-flash)`, `gemini_quota_exceeded`, `gemini_error (4xx: ...)`, or `rule_fallback`. The frontend shows the badge verbatim.

## Diagram 10 - LLM strict-prompting protocol


```mermaid
sequenceDiagram
  participant p0
  participant p1
  participant p2
  p0->>p1: GET /recommend/{uid}/
  p1->>p2: configure(api_key)
  p1->>p2: prompt = \User history: X, Y, Z.\nCand…
  p2->>p1: A, C, F (hallucinated), J {
  p1->>p0: [A, C, matched-42, J, ...]\nmethod: ge…
```

When you trace this in real terms, "context" is just a string with a shape. The discipline is in shaping it.

## Diagram 10a - Gemini fallback model rotation


```mermaid
flowchart TD
  n0["Start Gemini call"]
  n1["Sleep 60s"]
  n2["Rotate to next model"]
  n3["Stop. Surface gemini_error"]
  n4["Z"]
  n5["Quota"]
  n6["Auth"]
  n7["Server"]
  n8["success"]
  n9["yes"]
  n10["yes"]
  n11["yes"]
```

The 6-model list isn't just belt-and-braces - it's a deliberate cost/latency cascade. `gemini-1.5-flash` is tried first because it's cheapest; we only escalate if it fails.

---

## 7. Smart semantic search (with offline fallback)

`LIKE '%query%'` was the V1 find-by-name behaviour. It's _fine_ for known keywords but misses the entire intent layer. "warm jackets" ought to find coats and hoodies, not literally the word "warm".

### Online: let the LLM return product IDs

We feed Gemini the catalog as `[{id, name, category}, ...]`, ask it to return comma-separated IDs (not names). Parsing IDs is robust to hallucination - any non-existent ID simply doesn't match a row in the category slice we render.

### Offline: a curated synonyms map

For cold querying, a small dictionary ships with the demo:

- `warm` -> `jackets, parkas, hoodies, blankets`
- `cold` -> same
- `gaming` -> `monitors, mouse, keyboard, headphones`
- `outdoor` -> `tents, lamps, backpacks, water bottles`

The LLM does better, but the offline fallback does **okay enough** to keep the demo credibly working in airplane mode.

## Diagram 11 - Search paths


```mermaid
flowchart TD
  n0["Filter catalog by category"]
  n1["Synonym map<br/><small>warm -#gt; jackets, parkas, blankets, hoodies</small>"]
  n2["Gemini<br/><small>return comma-separated IDs from catalog</small>"]
  n3["Query input"]
  n4["Validate IDs against live …"]
  n5["Results"]
  n6["no"]
  n7["yes"]
  n8["mismatch"]
  n9["good"]
  n10["API key?"]
```

Each path has a different latency profile; the offline path is <50 ms, the LLM path is ~700 ms. We log both so the demo spokesperson can decide which to showcase.

## Diagram 11a - Search endpoint decision tree


```mermaid
flowchart TD
  n0["Build catalog context:<br/><small>id, name, category for ALL products</small>"]
  n1["Synonym dict lookup"]
  n2["Return empty list"]
  n3["Fallback to synonym dict"]
  n4["Parse comma-separated IDs"]
  n5["Prompt: 'Return only<br/><small>comma-separated product IDs'</small>"]
  n6["Render matching rows"]
  n7["GET /api/search/?q=..."]
  n8["Out"]
  n9["yes"]
  n10["no"]
  n11["no"]
```

Why IDs instead of names for search? Because `42, 17, 3` either matches rows or it doesn't. There's no fuzzy-match ambiguity.

---

## 8. Dynamic product details & synthesised pros/cons

Click a product card and a detail panel opens. Some bits are deterministic (the image, the specs column). The **AI bit** is a button labelled _"Analyse with AI"_. Click it, and `/api/products/<pk>/ai-details/` returns:

```json
{
  "summary": "Compact 4K HDR display for small rooms.",
  "pros": ["... 2-line bullet", "... 2-line bullet"],
  "cons": ["... 2-line bullet", "... 2-line bullet"]
}
```

We force the LLM to return a JSON block (with a regex scrape if needed). Pure-text outputs are rejected - the UI demands structure.

## Diagram 12 - Forcing structured JSON out of the LLM


```mermaid
flowchart TD
  n0["genai.GenerativeModel.gene…"]
  n1["Regex scan for a JSON fenc…"]
  n2["json.loads"]
  n3["POST /products/pk/ai-detai…"]
  n4["Raw text response"]
  n5["Wrap the whole text as sum…"]
  n6["Cons"]
  n7["Out"]
  n8["prompt = 'Return only JSON:"]
```

Two failure modes for free:
- LLM emits code fences; we strip them
- LLM refuses to JSON; we degrade gracefully

Either way, the UI never breaks.

## Diagram 12a - AI details request with caching rationale


```mermaid
flowchart TD
  n0["GET /api/products/pk/ai-de…"]
  n1["Prompt → generate_content"]
  n2["MaterialPanel opens"]
  n3["Parse JSON from response"]
  n4["User clicks product card"]
  n5["Cached render"]
  n6["Return static template:<br/><small>summary = product.name + category</small>"]
  n7["Store in selectedProductAi…"]
  n8["yes"]
  n9["no"]
  n10["yes"]
  n11["no"]
```

Why no server-side cache? Because the demo runs on SQLite and the product set is ~50 rows. A Redis layer would be a yak-shave we don't need; the LLM latency is acceptable for a stakeholder demo.

---

## 9. The in-app shopping assistant

A floating bubble at the bottom-right opens a chat panel. The user types a question ("What electronics do you recommend?"). The frontend POSTs to `/api/chatbot/`, the backend composes a system prompt that injects the catalog as context, and the LLM responds conversationally.

The bot is strictly read-only against the catalogue - it cannot perform actions. That keeps the trust boundary obvious.

## Diagram 13 - Chatbot async state


```mermaid
flowchart TD
  n0["Bubble idle"]
  n1["Typing"]
  n2["Posting"]
  n3["Thinking"]
  n4["Rendering"]
  n5["initial"]
```

The asymmetry between the happy path and the error path is important. **Errors don't bubble as red toast** - they degrade to a polite "Here are some popular items:" so the user never feels stranded.

## Diagram 13a - Chatbot context assembly


```mermaid
flowchart TD
  n0["Build messages array:<br/><small>system + history + user</small>"]
  n1["chatbot_assist → genai.Gen…"]
  n2["Inject catalog:<br/><small>id, name, category, price for all products</small>"]
  n3["Return canned response:<br/><small>'Try our catalogue below!'</small>"]
  n4["User message"]
  n5["Append bot bubble"]
  n6["Return text response"]
  n7["System prompt assembly"]
  n8["no"]
  n9["yes"]
  n10["Gemini<br/><small>key?</small>"]
```

The catalog is injected as a system preamble so the bot can answer "Do you have anything under $50?" without a database round-trip.

---

## 10. Infrastructure & dev experience

### Docker Compose, one command

`docker-compose.yml` builds two services: `backend` (Python 3.12-slim) and `frontend` (Node 20-alpine + Vite dev server). The bind mounts are subtle - they tolerate container rebuild, but they expose dev code paths in the host for editing without going through `docker cp`.

## Diagram 14 - Docker-Compose topology


```mermaid
flowchart TD
  n0["backend service<br/><small>build: ./backend ports: 8000:8000 volumes: .…</small>"]
  n1["frontend service<br/><small>build: . Dockerfile.frontend ports: 5173:517…</small>"]
  n0 --> n1
```

Three intentional choices:
- `restart: always` - the demo screenshot taken two hours later still works
- `volumes: ./backend:/app` - editing models in the host reflects immediately
- `/app/node_modules` named volume - host edits don't blow away the deps

## Diagram 14a - Docker image layer composition


```mermaid
flowchart TD
  n0["FROM python:3.12-slim"]
  n1["apt-get build-essential"]
  n2["COPY requirements.txt"]
  n3["pip install -r requirement…"]
  n4["COPY . /app"]
  n5["EXPOSE 8000"]
  n6["CMD runserver"]
  n7["FROM node:20-alpine"]
  n8["WORKDIR /app"]
  n9["COPY package*.json"]
  n10["npm install"]
  n11["COPY . /app"]
```

Layers are cached aggressively. Changing `views.py` reuses the pip layer; changing `package.json` reuses the node layer. Rebuilds after a single-file edit are typically under 20 seconds.

### The reseed button (a tiny magic trick)

The top admin bar has a button labelled _"Reset Database"_. Click it, and the entire catalogue + orders are wiped and re-seeded from two SQL files (`Products.sql`, `PurchaseOrder.sql`). The backend uses `connection.cursor()` on the raw sqlite connection to run the script, which Django's ORM doesn't otherwise expose.

## Diagram 15 - The reseed round-trip


```mermaid
sequenceDiagram
  participant p0
  participant p1
  participant p2
  participant p3
  p0->>p1: POST {}
  p1->>p2: DELETE FROM purchase_orders
  p1->>p2: DELETE FROM products
  p1->>p2: DELETE FROM sqlite_sequence WHERE name…
  p1->>p3: read + executescript()
  p3->>p2: 50+ INSERTs products, ~30 inserts orders
  p1->>p0: 200 { reseeded: true } {
```

The "log in again" toast is a tiny budget: we know the demo user wants to re-paste creds or hop accounts. We tell them rather than letting the UI silently 401.

### Why use raw SQL for seeding (a confession)

`seed_db.py` reads SQL files via `connection.connection.executescript()`. Trade-offs:

- we can hand-edit fixtures in SQL and re-run them
- the demo product list reads cleanly as a spreadsheet alongside the screenshots
- downside: SQL syntax is dialect-bound (Postgres-port = rewrite)

For a demo that lives forever in SQLite, that's a fine trade.

## Diagram 15a - Reseed SQL file paths and env overrides


```mermaid
flowchart TD
  n0["200 reseeded: true"]
  n1["Execute SQL against SQLite…"]
  n2["Use env path"]
  n3["BASE_DIR/smartshop/fixture…"]
  n4["Use env path"]
  n5["BASE_DIR/smartshop/fixture…"]
  n6["Read files via executescri…"]
  n7["POST /api/reseed/"]
  n8["Return warning + continue"]
  n9["yes"]
  n10["no"]
  n11["yes"]
```

The env-driven paths mean the published repo never hardcodes `~/ ...` - a post-audit fix.

---

## 11. Shipping open source - the zero-to-one release

The repo goes from local folder to public GitHub. The step that matters most is the **security scrub** - skipped at your peril. The original draft of this section described five concrete actions; **after** the post was written the team ran a public-grade audit and found several gaps that those five actions alone did not catch. What the published repo currently ships (commits `00d5ad1` -> `8903a1d` -> `1625a91` -> `27e6991`) goes further than the list below.

Five concrete actions (the original v1 checklist; **aim higher than these today**):

### Action 1 - what NOT to commit

- `backend/.env` (any developer-local secrets)
- `backend/settings.json` (the runtime key store)
- `backend/db.sqlite3` (the demo database, may contain real-test users)
- `backend/.venv/`, `node_modules/`, `dist/` (heavy build artefacts)
- `*.pem`, `*.key`, `credentials*`

### Action 2 - what to commit instead

- `.env.example` - same shape as `.env`, **with placeholders**, so newcomers know what to fill in. Comments link to https://aistudio.google.com/app/apikey for the free Gemini key.
- `.gitignore` - Django + React + secrets, with explicit `**/db.sqlite3` so nested DBs don't slip in.
- `README.md` - one section per operating mode (Docker / no-Docker), with explicit security notes.

### Action 3 - inject SECRET_KEY through env, keep dev fallback

The default `django-insecure-...` SECRET_KEY Django ships is a publicly-known dev value. Two changes:

```python
SECRET_KEY = os.getenv(
    'DJANGO_SECRET_KEY',
    'django-insecure-DO-NOT-USE-IN-PRODUCTION',
)
```

The fallback preserves every developer's "runs-from-fresh-clone" experience. Production overrides the env var.

### Action 4 - verify with a live secret sweep

Before pushing to GitHub, sweep the staging tree for any `AIza...`, `sk-...`, `ghp_...` pattern. With `.gitignore` in place these should all return zero matches. Sweep the **remote** after pushing to confirm - GitHub's tree API lets us decode and grep every blob.

### Action 5 - choose visibility deliberately

Public repos are great for portfolios, but if the project has any environment-specific secrets we missed, private is fine, and GitHub lets you flip later. We picked public here for the demo - and committed to the live-sweep afterwards.

## Diagram 16 - Open-source release checklist


```mermaid
flowchart TD
  n0["Write .env.example<br/><small>placeholders only + docs link</small>"]
  n1["gh repo create<br/><small>--public or --private</small>"]
  n2["Apply .gitignore<br/><small>.env, settings.json, db.sqlite3, venv, node_m…</small>"]
  n3["Patch SECRET_KEY<br/><small>env-first with dev fallback (django-insecure-…</small>"]
  n4["git push origin main"]
  n5["Write README<br/><small>demo creds + setup + API key note + security …</small>"]
  n6["Local project<br/><small>ready to ship</small>"]
  n7["Done"]
  n8["hit"]
  n9["clean"]
  n10["hit"]
  n11["clean"]
```

The loop is real. We've needed two passes on real projects - the first push, the secret scan callout, the patch, the second push.

## Diagram 16a - Security audit findings mapped to code changes


```mermaid
flowchart TD
  n0["Hardcoded SECRET_KEY"]
  n1["ImproperlyConfigured raised<br/><small>DJANGO_ALLOW_INSECURE_DEV_KEY opt-in</small>"]
  n2["DEBUG=True hardcoded"]
  n3["_env_bool(DJANGO_DEBUG, Fa…"]
  n4["ALLOWED_HOSTS=[]"]
  n5["env-driven allowlist<br/><small>Docker-aware defaults</small>"]
  n6["CORS_ALLOW_ALL_ORIGINS"]
  n7["explicit allowlist<br/><small>DJANGO_CORS_ALLOW_ALL=1 escape hatch</small>"]
  n8["IDOR: buy used body user_id"]
  n9["IsAuthenticated<br/><small>request.user only qty 1-1000</small>"]
  n10["reseed/manage_settings pub…"]
  n11["IsAdminUser<br/><small>X-Admin-Token double-gate</small>"]
```

Each finding maps to one or more code-level fixes in the published repo.

---

## 12. What this all buys you

A portfolio reader who clones the repo and pushes a button gets:

- a working storefront with two services on `5173` and `8000`
- a one-click _"Reset Database"_ that brings the demo back to slide-deck state
- an admin bar to paste a Gemini key and watch the recommendation method transition from `rule_fallback` to `gemini (gemini-1.5-flash)` in real-time
- a chat bubble that explains the catalogue using the LLM as a shop assistant
- a public repo they can fork without leaking anyone's keys

A senior engineer reading the codebase gets a small, opinionated answer to "how do you wire an LLM into a CRUD app without surrendering the engineering quality": constraints, cascade, failover, named state, public release scrubbed and verified.

## Diagram 17 - What changed when AI was bolted on


```mermaid
flowchart TD
  n0["GET /products/"]
  n1["POST /buy/"]
  n2["GET /recommend/uid/"]
  n3["same-category dedupe"]
  n4["GET /recommend/uid/"]
  n5["Gemini prompt + diff-match"]
  n6["method = name of winner"]
  n7["same-category dedupe"]
```

Each rung adds optionality. Never optionality on top of a broken baseline - always optionality on top of a working baseline.

## Diagram 18 - Full-system data flow for the assessor


```mermaid
flowchart TD
  n0["Login / Register forms"]
  n1["Method badge"]
  n2["chatbot_assist"]
  n3["purchase_product"]
  n4["Product cards"]
  n5["Chatbot bubble"]
  n6["product_ai_details"]
  n7["difflib.get_close_matches"]
  n8["GenerativeModel"]
  n9["login_user"]
  n10["6-model fallback chain"]
  n11["(PurchaseOrder)"]
```

This is the complete wiring diagram. Every arrow is a real code path.

---

## 13. Closing notes for the curious

- **One person can ship this in a week.** The bulk is wiring, not thinking.
- **The hardest bug was the LLM hallucination diff-match.** `difflib.get_close_matches` with a 0.5 cutoff is the sweet spot.
- **The cheapest UX win was the "method" label.** Truth on the screen builds more trust than any marketing banner.
- **The OpenAI key field is dead code - for now.** Leave the seam, don't pretend it's wired.

The full source: [gitlab.com/nurazhar/lithan_smartshop](https://nurazhar.com/).

Bring your own Gemini key, run `docker compose up --build`, and try the _"Analyse with AI"_ chip on the 4K Smart TV. The rest will look after itself.

## Update: post-launch security audit

> Posted 2026-06-18: after this blog was drafted, the SmartShop repo was reviewed against a public-grade security audit. The original "Shipping Open Source" section marketed the security scrub as a clean set of five actions. The audit found real gaps in what those five actions actually covered; the remediations below are now live on `nurazhardotcom/lithan_smartshop` main.

### Findings vs remediations

| Audit finding | Code state now |
|---|---|

| Hardcoded `SECRET_KEY` fallback (`django-insecure-...`) | `settings.py` raises `django.core.exceptions.ImproperlyConfigured` on missing `DJANGO_SECRET_KEY`. Dev-only opt-in requires `DJANGO_ALLOW_INSECURE_DEV_KEY=1` plus `DJANGO_DEBUG=True`, and even then the fallback is the explicit marker `'django-insecure-DO-NOT-USE-IN-PRODUCTION'` rather than the original Django literal. |
| `DEBUG = True` hardcoded | `DEBUG = _env_bool("DJANGO_DEBUG", "False")` |
| `ALLOWED_HOSTS = []` | env-driven allowlist with safe Docker-aware dev defaults |
| `CORS_ALLOW_ALL_ORIGINS = True` | explicit allowlist via `DJANGO_CORS_ALLOWED_ORIGINS`; the open-CORS escape hatch requires `DJANGO_CORS_ALLOW_ALL=1` |
| IDOR: `purchase_product` honoured a client-supplied `user_id` | now `IsAuthenticated`, uses only `request.user`, validates `quantity` as int in `[1, 1000]` |


**Continued**


| Audit finding | Code state now |
|---|---|

| `reseed_db`, `manage_settings`, and `buy` were `@permission_classes([AllowAny])` | `reseed_db` and `manage_settings` are `IsAdminUser`; `buy` is `IsAuthenticated`; `reseed_db` has an optional `X-Admin-Token` double-gate when `DJANGO_ADMIN_RESET_TOKEN` is set |
| `reseed_db`/`seed_db.py` hardcoded `~/ ...` fixture paths | env-driven `RESEED_PRODUCTS_SQL` / `RESEED_PURCHASE_SQL` (configurable) with safe `BASE_DIR/smartshop/fixtures/*.sql` defaults; missing files are tolerated by `reseed_db` with a warning |
| `settings.json` written to a hardcoded `BASE_DIR/settings.json` | routed through `settings.SETTINGS_JSON_PATH` (configurable via `DJANGO_SETTINGS_JSON`) |
| No rate limiting on auth endpoints | `@ratelimit(key='ip', rate='5/m', method='POST', block=True)` on `register_user`; `@ratelimit(...rate='10/m', ...)` on `login_user`. DRF defaults `60/min` anon and `240/min` user, both env-tunable |
| Several views returned `Response({"error": str(e)})` | replaced with `logger.exception(...)` + generic `{"error": "Internal error"}` body |
| `docker-compose.yml` was not passing secret env into the backend container | now declares `DJANGO_SECRET_KEY` as required via `${VAR:?...}` and wires DEBUG, ALLOWED_HOSTS, CORS, throttle rates, optional Gemini/OpenAI/admin-reset-token, settings-JSON path, and reseed-path overrides |

### Demo-grade shortcuts still in the repo

These are intentional - they power the one-click demo flow that the talk hinges on - and they are documented in the SmartShop README under **Security Notes for Reviewers**. **Replace them before any non-demo use:**

- `password123` for the seeded `admin1` and `admin2` users (so the demo speaker can log in immediately).
- SQLite as the database (no concurrent-write semantics).
- The historic literal `[REDACTED]-...` still exists in commits `<= 76aab40` of the public git history. Anyone who cloned before the audit commits should treat it as compromised even though the running source no longer carries it.

### What you do before deploying this anywhere real

1. Generate a fresh `DJANGO_SECRET_KEY` and put it in `.env`. The README has the one-liner: `python -c "import secrets; print(secrets.token_urlsafe(64))"`.
2. Set `DJANGO_ADMIN_RESET_TOKEN` so even an `is_staff=True` user cannot trigger reseed alone.
3. Override the seed passwords via `SEED_ADMIN1_PASSWORD` / `SEED_ADMIN2_PASSWORD` env vars, or just delete the demo accounts entirely.
4. If you cloned the repo before the audit commits landed, rotate anything ever derived from the historic `SECRET_KEY` literal.

### Why this post is still worth reading

The architecture narrative (Django REST + React + Vite + Gemini), the AI cascade (history check -> Gemini cascade -> category fallback), the `difflib.get_close_matches` hallucination-mapper, the model fallback chain (`gemma-2-27b` -> `gemini-1.5-flash` -> ...), the Docker topology, and the open-source release checklist shape - all of that is still correct. What the audit forced was the operational stance: configuration was a precondition, not an ideal. The post captures the shape; the remediations make the shape deployable.

Full source lives at [gitlab.com/nurazhar/lithan_smartshop](https://nurazhar.com/); live security posture lives in its README under "Security Notes for Reviewers".