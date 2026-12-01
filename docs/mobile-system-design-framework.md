# Mobile System Design Framework

A reusable, step-by-step framework for designing mobile systems. Use this document as a checklist and deep reference when designing any mobile feature or system (e.g. social feed, push notifications, checkout cart). Each section is exhaustive: goals, decisions, options, trade-offs, mobile-specific concerns, and how it applies to three example systems.

---

## How to Use This Framework

1. **Run the sections in order** for a new system; skip only when explicitly not applicable (e.g. "Sync" for a read-only, online-only feature).
2. **Answer the key decisions** in each section; document your choices and rationale.
3. **Use the three examples** (Feed, Push, Cart) to calibrate depth—your system will sit somewhere among them on each dimension.
4. **Revisit** when requirements or scale change; the framework is iterative.

### Step-by-step framework (interview walkthrough)

Use this flow to explain your design process in order:

```mermaid
flowchart LR
  subgraph steps [Mobile System Design - 10 Steps]
    S1[1. Requirements]
    S2[2. Data Model]
    S3[3. API Design]
    S4[4. Client State]
    S5[5. Caching]
    S6[6. Sync]
    S7[7. Real-time Push]
    S8[8. Security]
    S9[9. Perf Reliability]
    S10[10. Observability]
    S1 --> S2 --> S3 --> S4 --> S5 --> S6 --> S7 --> S8 --> S9 --> S10
  end
```

```mermaid
flowchart TB
  Start[New mobile system] --> R[1. Requirements and scope]
  R --> D[2. Data model and ownership]
  D --> A[3. API design and contracts]
  A --> C[4. Client architecture and state]
  C --> Cache[5. Caching and freshness]
  Cache --> Sync[6. Sync offline conflict resolution]
  Sync --> Push[7. Real-time and push]
  Push --> Sec[8. Security and identity]
  Sec --> Perf[9. Performance and reliability]
  Perf --> Obs[10. Observability and operations]
  Obs --> Done[Document and iterate]
```

---

## Section 1: Requirements & Scope

### Goals

- Align stakeholders on what is in and out of scope.
- Define success criteria and constraints so later design choices are traceable.
- Capture scale and non-functional requirements that drive architecture (caching, sync, APIs).

### 1.1 Functional Requirements

**What to capture**

- **User actions**: What can the user do? (view, create, update, delete, share, etc.)
- **Actors**: End user, background jobs, admin, other services.
- **Boundaries**: What is explicitly out of scope (e.g. "no edit after 24h", "no bulk delete").

**Decision checklist**

- List every user-facing operation and its preconditions/postconditions.
- For each operation: who can do it, from where (online/offline), and what happens on failure.

### 1.2 Non-Functional Requirements (NFRs)

**Latency**

- **Target**: p50, p95, p99 for critical paths (e.g. "feed first screen in &lt; 2s", "add to cart &lt; 500ms").
- **Mobile impact**: Network variability (4G/3G/weak), cold start, and background limits (iOS/Android) affect perceived latency more than server response time alone.

**Availability**

- **Target**: e.g. 99.9% for reads, 99.5% for writes; or "best effort" for non-critical features.
- **Mobile impact**: Offline capability and local-first behavior can keep the app "available" even when the backend is not.

**Consistency**

- **Strong**: After a write, all reads see the new value (e.g. cart total, payment status).
- **Eventual**: Replicas catch up over time; temporary staleness is acceptable (e.g. feed, likes count).
- **Mobile impact**: Offline writes force a decision: strong consistency only when online, or eventual consistency with conflict resolution.

**Scale (order-of-magnitude)**

- **Users**: DAU/MAU, growth rate.
- **Throughput**: Reads/sec and writes/sec at peak; per user and global.
- **Data volume**: Size per entity, retention, total storage.
- **Mobile impact**: Client storage and bandwidth quotas; avoid unbounded growth (e.g. feed cache cap, cart item limit).

### 1.3 Success Metrics

- **Engagement**: Time in app, sessions, scroll depth (feed), conversion (cart).
- **Correctness**: Delivery rate (push), cart accuracy, feed freshness.
- **Reliability**: Error rate, crash rate, sync success rate.
- **Performance**: Time to first byte, time to interactive, battery impact.

### 1.4 Mobile-Specific Constraints

- **Battery**: Minimize wake-ups, background work, and polling; prefer push or efficient pull.
- **Network**: Assume flaky, slow, or metered; design for offline and low bandwidth.
- **Storage**: Limited local DB and cache; define eviction and size caps.
- **OS limits**: Background execution time (iOS), Doze (Android), notification rate limits.
- **Lifecycle**: App can be killed anytime; no assumption of long-lived in-memory state.

### Diagram: Requirements dimensions (Section 1)

```mermaid
flowchart TB
  subgraph req [Requirements and scope]
    FR[Functional requirements]
    NFR[Non-functional requirements]
    SM[Success metrics]
    MC[Mobile constraints]
  end
  FR --> UActions[User actions]
  FR --> Actors[Actors and boundaries]
  NFR --> Lat[Latency]
  NFR --> Avail[Availability]
  NFR --> Cons[Consistency]
  NFR --> Scale[Scale]
  SM --> Engage[Engagement]
  SM --> Correct[Correctness]
  SM --> Rel[Reliability]
  MC --> Battery[Battery]
  MC --> Network[Network]
  MC --> Storage[Storage]
  MC --> Lifecycle[App lifecycle]
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **Primary ops** | Read (scroll), refresh, like, comment, share | Deliver message to device; track delivery/open | Add, update, remove item; set quantity; apply promo |
| **Latency** | First screen &lt; 2s; scroll smooth | Delivery within seconds to minutes | Add to cart &lt; 500ms; checkout flow &lt; 5s |
| **Consistency** | Eventual (likes, counts) | At-least-once or best-effort | Strong for total and inventory; eventual for recommendations |
| **Scale** | Very high read QPS; moderate writes | High fan-out (one event → many devices) | Moderate; spikes at campaigns |
| **Offline** | Read cached feed; queue likes | N/A (delivery is server→device) | Edit cart offline; sync on reconnect |
| **Success metrics** | Scroll depth, time to first item | Delivery rate, open rate, opt-out rate | Conversion, cart abandonment, sync conflicts |

---

## Section 2: Data Model & Ownership

### Goals

- Define entities, relationships, and lifecycle.
- Decide **who owns what**: server is source of truth vs client can own temporary or replicated state.
- Choose consistency model and identity strategy so APIs and sync are coherent.

### 2.1 Entities & Relationships

**What to define**

- **Core entities**: e.g. User, Post, Like, Comment (feed); Device, Message, DeliveryRecord (push); Cart, LineItem, Promotion (cart).
- **Relationships**: One-to-many, many-to-many; ownership (e.g. Cart belongs to User, LineItem belongs to Cart).
- **Cardinality**: Bounds (e.g. max items per cart, max recipients per push campaign).
- **Lifecycle**: Create, update, delete, archive; soft delete vs hard delete.

**Decision checklist**

- Normalize for consistency and avoid duplication; denormalize where read performance or offline access requires it.
- Document which fields are immutable after create (e.g. order ID) vs mutable (e.g. cart quantity).

### 2.2 Ownership: Client vs Server

**Server as single source of truth (SSOT)**

- Server owns canonical state; client holds a cache or replica.
- Use when: multi-device consistency, compliance, or complex business rules (e.g. pricing, inventory).
- Client may hold **optimistic** or **pending** state that is reconciled after sync.

**Client as owner (for some state)**

- Client owns state until explicitly synced (e.g. draft post, local cart before login).
- Use when: offline-first, low latency, or state that has no server representation yet.
- Requires clear **handoff** when syncing (e.g. merge cart on login, submit draft).

**Hybrid**

- Some entities server-owned (e.g. Product, Order), some client-owned temporarily (e.g. unsent like, local cart copy).
- Define **sync boundaries**: what is pushed/pulled and when.

### 2.3 Consistency Model

- **Strong**: Linearizable or sequential consistency; use for cart total, payment, inventory deduction.
- **Eventual**: All replicas converge; use for feed, likes, counts.
- **Causal**: Preserve cause-effect order; use when ordering matters (e.g. comments, activity log).
- **Mobile impact**: Offline writes imply eventual consistency for those writes; define conflict resolution and visibility rules (e.g. "last-write-wins" or "server wins after sync").

### 2.4 Identity & Idempotency

- **Stable IDs**: Server-issued IDs for all server-owned entities (UUID or snowflake); client never invents server IDs.
- **Client-generated IDs**: For drafts or offline-created items; use UUIDs to avoid collisions; server may replace with canonical ID after sync.
- **Idempotency keys**: For writes (e.g. "add to cart", "send push"); client sends a key so retries do not duplicate side effects.
- **Version/ETag**: For optimistic concurrency; client sends version so server can reject conflicting updates.

### 2.5 Schema Considerations (Mobile)

- **Pagination**: Cursor or offset; cursor preferred for large lists (feed, activity).
- **Sparse data**: Only send fields that are needed for the client view to save bandwidth.
- **Evolution**: Add optional fields; avoid breaking changes; version APIs and/or DTOs.

### Diagram: Data ownership (Section 2)

```mermaid
flowchart LR
  subgraph ownership [Who owns the data]
    Server[Server SSOT]
    Client[Client owner]
    Hybrid[Hybrid]
  end
  Server --> |"Use when: multi-device, compliance"| S1[Client holds cache or replica]
  Client --> |"Use when: offline-first, draft"| C1[Sync handoff later]
  Hybrid --> |"Server + client-owned temp state"| H1[Clear sync boundaries]
```

```mermaid
flowchart TB
  subgraph feed [Feed entities]
    User1[User]
    Post[Post]
    Like[Like]
    Comment[Comment]
    User1 --> Post
    Post --> Like
    Post --> Comment
  end
  subgraph push [Push entities]
    Device[Device]
    Message[Message]
    Delivery[DeliveryLog]
    Device --> Message
    Message --> Delivery
  end
  subgraph cart [Cart entities]
    User2[User]
    Cart[Cart]
    LineItem[LineItem]
    User2 --> Cart
    Cart --> LineItem
  end
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **Core entities** | Post, User, Like, Comment, Timeline | Device, Token, Message, Campaign, DeliveryLog | Cart, LineItem, Product, Promotion, Price |
| **Owner** | Server (posts, likes); client caches feed | Server (messages, delivery state) | Server (cart after login); client (local cart pre-login or offline) |
| **Consistency** | Eventual for feed and counts | At-least-once delivery; eventual for read receipts | Strong for totals and inventory; eventual for recommendations |
| **IDs** | Server post ID; client idempotency key for like | Server message ID; device token from FCM/APNs | Server cart ID; client idempotency for add-to-cart |
| **Lifecycle** | Post immutable content; soft delete | Message sent → delivered → read (optional) | Cart created → items added → converted to order or abandoned |

---

## Section 3: API Design & Contracts

### Goals

- Define clear, stable contracts between client and backend (and between services).
- Support pagination, versioning, and idempotency so the system scales and remains maintainable.
- Minimize round trips and payload size for mobile.

### 3.1 Protocol & Style

**REST**

- Resource-oriented URLs; GET (read), POST (create), PUT/PATCH (update), DELETE.
- Stateless; cacheable where appropriate (GET with Cache-Control).
- Good for: CRUD, simple queries, broad tooling and familiarity.

**GraphQL**

- Single endpoint; client requests exact fields and shape; good for reducing over-fetching and under-fetching.
- Requires schema discipline and query cost controls (depth limits, complexity) to avoid abuse.
- Good for: feed (nested post + author + likes), flexible UIs, multiple clients.

**gRPC**

- Binary, typed, streaming; efficient for high throughput and service-to-service.
- Less natural for browser/mobile without a proxy; good for internal or mobile SDKs that support it.
- Good for: real-time streams, bulk sync, internal APIs.

**Choice criteria**

- Team familiarity, tooling, and client support (e.g. GraphQL on iOS/Android).
- Need for streaming (gRPC/WebSocket) vs request/response (REST/GraphQL).
- Caching: REST and HTTP caching are well understood; GraphQL often requires custom cache layers.

### 3.2 Resource Design

- **Coarse vs fine**: Coarse (e.g. one "feed" endpoint) reduces round trips; fine (e.g. per-resource) gives flexibility and cache granularity.
- **Naming**: Plural nouns for collections (`/posts`), stable identifiers (`/posts/{id}`); avoid verbs in URLs.
- **Hierarchy**: Reflect ownership (e.g. `/users/me/cart/items`) but avoid deep nesting (e.g. &lt; 3 levels).

### 3.3 Pagination

- **Cursor-based**: Opaque cursor (e.g. timestamp + ID); stable under insertions/deletions; use for feed, activity streams.
- **Offset-based**: `limit` + `offset`; simple but unstable under churn; use for admin or small lists.
- **Page-based**: Fixed page size; simple UX but poor for large datasets.
- **Mobile**: Prefer cursor-based for infinite scroll; specify `limit` max (e.g. 20–50) to protect backend and control payload.

### 3.4 Request/Response Shape

- **Request**: Minimal required fields; optional filters and sort; idempotency key in header or body for writes.
- **Response**: Consistent envelope (e.g. `{ data, meta, errors }`); use `meta` for cursor, total count (if any), and trace IDs.
- **Errors**: Structured codes and messages; distinguish client (4xx) vs server (5xx) and retriable vs non-retriable.
- **Mobile**: Compress (gzip/Brotli); avoid sending unused fields (field selection in GraphQL or sparse fieldsets in REST).

### 3.5 Versioning

- **URL**: `/v1/feed`, `/v2/cart`—explicit, cache-friendly.
- **Header**: `Accept-Version: 1`—keeps URL stable.
- **Field-based**: New optional fields; deprecate old fields with sunset date.
- **Mobile**: Support at least one prior version during app rollout; use feature flags or backend flags to toggle new behavior.

### 3.6 Idempotency

- **Key**: Client sends `Idempotency-Key: <uuid>` for mutating requests (add to cart, send push, create order).
- **Storage**: Server stores key → response for a TTL (e.g. 24h); same key returns stored response.
- **Scope**: Per operation type and resource (e.g. per cart, per campaign); define key space clearly.
- **Mobile**: Generate key once per user action; retry with same key on network failure to avoid duplicates.

### 3.7 Rate Limiting & Quotas

- **Per user / per device**: Protect backend and prevent abuse.
- **Per endpoint**: Stricter for expensive or write operations.
- **Headers**: `X-RateLimit-Limit`, `X-RateLimit-Remaining`, `Retry-After` so client can back off and show UX.
- **Mobile**: Implement exponential backoff and respect Retry-After; queue non-critical requests when over limit.

### Diagram: API request flow with idempotency (Section 3)

```mermaid
sequenceDiagram
  participant Client
  participant API
  participant Store
  Client->>API: Request + Idempotency-Key
  alt First request
    API->>Store: Execute and store response by key
    Store-->>API: Stored
    API-->>Client: 200 + response
  else Retry same key
    API->>Store: Lookup key
    Store-->>API: Existing response
    API-->>Client: 200 + same response "no duplicate"
  end
```

```mermaid
flowchart LR
  subgraph protocol [Protocol choice]
    REST[REST]
    GQL[GraphQL]
    gRPC[gRPC]
  end
  REST --> |CRUD cacheable| Use1[Simple APIs]
  GQL --> |"Exact fields, nested"| Use2[Feed flexible UI]
  gRPC --> |"Streaming, internal"| Use3[Real-time sync]
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **Protocol** | REST or GraphQL (flexible fields for feed + nested data) | REST (send, list, ack); or internal queue/worker API | REST (cart CRUD, apply promo, checkout) |
| **Pagination** | Cursor (timestamp + post ID); limit 20–30 | Cursor for delivery history; no pagination for send | Cart is one resource; list items in cart (small, usually no cursor) |
| **Key endpoints** | GET feed?cursor=&limit=, POST like (idempotency key), GET post/:id | POST send (idempotency), GET deliveries, POST ack | GET cart, POST cart/items (idempotency), PATCH item, POST checkout |
| **Versioning** | /v1/ or Accept-Version for feed shape changes | Version for payload schema (e.g. rich notification) | Version for cart schema and pricing rules |
| **Idempotency** | Like, comment, share | Send message, ack delivery | Add item, apply promo, checkout |

---

## Section 4: Client Architecture & State

### Goals

- Define a single, clear model for client state (UI state, cached server state, and pending local state).
- Support offline, lifecycle transitions, and consistent UX without unnecessary complexity.

### 4.1 State Categories

**Server state (replicated on client)**

- Data that originates from the backend: feed items, cart, user profile.
- Can be stale; define freshness and invalidation (see Caching & Freshness).
- Typically read via API and stored in local DB or in-memory cache.

**Client/UI state**

- Transient: scroll position, modal open/closed, form draft.
- Does not need to sync to server; can be lost on process death unless explicitly persisted (e.g. restore scroll).

**Pending local state (optimistic / offline)**

- User actions not yet confirmed by server: unsent like, offline cart change, queued comment.
- Must be tracked separately so they can be retried, rolled back, or merged on sync.

### 4.2 Single Source of Truth (SSOT) per Data Type

- **One place** that owns each piece of state (e.g. "feed list" lives in local DB populated by API + sync).
- **Derived state**: Compute from SSOT (e.g. cart total from line items); avoid duplicating derived values as primary state.
- **UI state**: Form inputs and visibility can live in component state or a dedicated UI store; keep separate from server/pending state.

### 4.3 Local Persistence

- **When to persist**: Anything that must survive app kill: cached feed, cart, pending actions, tokens.
- **Where**: SQLite (or Room/Realm) for structured, queryable data; key-value for simple flags and small blobs.
- **Migrations**: Version schema; support additive migrations and back-compat for old app versions during rollout.

### 4.4 State Machines (Where Helpful)

- **Use for**: Well-defined flows with distinct states and transitions (e.g. checkout: cart → address → payment → confirmation).
- **Benefits**: Prevents invalid transitions; makes edge cases (back, cancel, failure) explicit.
- **Mobile**: Model app lifecycle (foreground/background/killed) and network (online/offline) where they affect these flows.

### 4.5 Offline-First vs Online-First

- **Offline-first**: App works without network; local DB is primary; sync when connected; good for feed (read), cart (edit).
- **Online-first**: App requires network for core actions; cache for performance and brief offline; good for real-time collaboration or when server is always authoritative.
- **Hybrid**: Read offline (cached feed), write queue (likes, cart); sync when online; conflict resolution for writes.

### 4.6 Lifecycle Handling

- **Foreground**: Normal API calls, real-time updates, fresh cache.
- **Background**: Minimize work; finish critical sync or upload; respect OS time limits.
- **Killed**: No code runs; rely on persisted state and push (e.g. high-priority notification) to bring user back.
- **Mobile**: Save state before backgrounding; restore from DB on launch; avoid assuming in-memory state exists.

### Diagram: Client state categories and SSOT (Section 4)

```mermaid
flowchart TB
  subgraph state [Client state categories]
    ServerState[Server state]
    UIState[UI state]
    PendingState[Pending state]
  end
  ServerState --> |"Feed, cart, profile"| FromAPI[From API and cache]
  UIState --> |"Scroll, modal, form"| Transient[Transient]
  PendingState --> |"Unsent like, offline cart"| Queue[Retry or merge on sync]
  FromAPI --> SSOT[Single source of truth per data type]
  Queue --> SSOT
```

```mermaid
flowchart LR
  subgraph lifecycle [App lifecycle and state]
    FG[Foreground]
    BG[Background]
    Killed[Killed]
  end
  FG --> |"Normal API, fresh cache"| Normal[Normal ops]
  BG --> |"Minimize work, OS limit"| Finish[Finish critical sync]
  Killed --> |"No code"| Persist[Persisted state only]
  Persist --> |"On next launch"| Restore[Restore from DB]
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **Server state** | Feed items, post details, likes count | Delivery state, notification history | Cart, line items, pricing |
| **UI state** | Scroll position, pull-to-refresh, expanded comments | In-app message list open/closed | Step in checkout, form fields |
| **Pending state** | Queued likes/comments (offline) | N/A (client is consumer) | Local cart edits before sync |
| **SSOT** | Local DB for feed; API refill + invalidation | Server; client only displays and acks | Server cart when online; local when offline |
| **Persistence** | Feed cache, queued actions | Notification history (optional) | Cart + pending ops |
| **Offline** | Read cache; queue writes | N/A | Full cart CRUD offline; sync on connect |

---

## Section 5: Caching & Freshness

### Goals

- Reduce latency and bandwidth and support offline read by caching the right data at the right layer.
- Define freshness rules so users see data that is "good enough" and know when it is stale.

### 5.1 What to Cache

- **Read-heavy, slowly changing**: Profile, settings, static config.
- **Read-heavy, time-sensitive**: Feed, notifications list; use short TTL or explicit invalidation.
- **Computed or expensive**: Ranked feed, recommendations; cache server-side and/or client-side with TTL.
- **Avoid caching**: Real-time balance, live inventory (or cache with very short TTL and invalidate on write).

### 5.2 Where to Cache

- **Client memory**: Fast; lost on kill; use for current session (e.g. current user, in-memory feed slice).
- **Client disk**: Survives kill; use for feed cache, cart, offline queue.
- **CDN**: Static assets, public read-only content; not for personalized feed.
- **Server**: Application cache (e.g. Redis) for hot data, session, or rate limits; reduce DB load.
- **Mobile**: Prefer client disk for anything that improves offline or launch time; cap size and evict by policy.

### 5.3 Freshness Strategies

- **TTL (time-to-live)**: Cache valid for X seconds; simple but can show stale data until expiry.
- **Explicit invalidation**: Server or client invalidates on event (e.g. new post, cart change); more accurate, more complex.
- **Stale-while-revalidate**: Serve stale cache immediately; refresh in background; good for feed and list UIs.
- **Version/ETag**: If-none-match requests; 304 Not Modified when unchanged; saves bandwidth.
- **Mobile**: Combine TTL with "pull-to-refresh" and push invalidation (e.g. push event "invalidate feed") for balance.

### 5.4 Cache Keys & Scope

- **Key**: User + resource + optional params (e.g. `feed:user123:cursor_xyz`); avoid collisions between users.
- **Scope**: Per user for personalized data; global for public content.
- **Size**: Cap entries and total size; evict LRU or by priority (e.g. keep recent feed, drop old).

### 5.5 Write-Through vs Write-Behind

- **Write-through**: Update cache when writing to server; keeps cache correct but adds latency.
- **Write-behind**: Queue write; update local cache optimistically; sync later; risk of divergence and conflict.
- **Mobile**: Optimistic UI + write-behind for likes, cart; write-through or explicit invalidation after sync for critical data.

### Diagram: Cache layers and freshness (Section 5)

```mermaid
flowchart TB
  subgraph layers [Where to cache]
    Mem[Client memory]
    Disk[Client disk]
    CDN[CDN]
    ServerCache[Server cache]
  end
  Mem --> |"Fast, lost on kill"| Session[Current session]
  Disk --> |"Survives kill"| Offline[Feed cache, cart]
  CDN --> |"Static, public"| Assets[Assets]
  ServerCache --> |"Redis, hot data"| ReduceDB[Reduce DB load]
```

```mermaid
flowchart LR
  Request[Client request] --> CheckCache{In cache?}
  CheckCache --> |Yes and fresh| Serve[Serve from cache]
  CheckCache --> |Yes stale| StaleReval[Stale-while-revalidate]
  CheckCache --> |No| Fetch[Fetch from API]
  StaleReval --> Serve
  StaleReval --> Fetch
  Fetch --> UpdateCache[Update cache]
  Serve --> Response[Response to UI]
  UpdateCache --> Response
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **What** | Feed pages, post details, like counts | Delivery list, badge count | Cart, line items, product snapshot |
| **Where** | Client disk + memory; server-side ranked feed | Client for list; server for delivery state | Client disk (and server when online) |
| **Freshness** | Stale-while-revalidate; TTL 5–15 min; push invalidation on new post | TTL short or on-demand when opening app | Strong: invalidate on any cart change; TTL for product info only |
| **Eviction** | LRU by age; cap total feed items | Limit list size (e.g. last 50) | Keep full cart; evict product cache by LRU |
| **Invalidation** | Push "new posts" or "refresh feed"; pull-to-refresh | On open; optional push for badge | On add/update/remove; after checkout clear |

---

## Section 6: Sync, Offline & Conflict Resolution

### Goals

- Allow offline writes and sync them to the server without data loss or inconsistent state.
- Define conflict detection and resolution so merged state is correct and predictable.

### 6.1 Sync Direction & Triggers

- **Pull**: Client fetches latest from server (on launch, pull-to-refresh, or periodic).
- **Push**: Server sends updates to client (via push channel or WebSocket); client applies to local store.
- **Bidirectional**: Client pushes pending changes; server pushes server-side updates; need ordering and conflict handling.
- **Triggers**: App open, network restore, user action (e.g. "sync now"), or timer (throttled).
- **Mobile**: Prefer pull on foreground + push when possible; avoid aggressive polling to save battery.

### 6.2 Pending Write Queue

- **Representation**: Queue of operations (op type, entity, payload, client timestamp, idempotency key).
- **Ordering**: Preserve order per entity or per user; server may reorder by causality if needed.
- **Retry**: Exponential backoff; max retries; dead-letter or user-facing "sync failed" after threshold.
- **Mobile**: Persist queue to disk; survive app kill; limit queue size and prune old failed items with user notification.

### 6.3 Conflict Detection

- **Version/ETag**: Server returns version; client sends it on update; server rejects if version changed (optimistic locking).
- **Timestamp**: Compare client and server timestamps; use for LWW or merge rules.
- **Vector clocks / CRDTs**: For distributed edits without central ordering; more complex, use when needed (e.g. collaborative doc).
- **Mobile**: At least version or timestamp for server-owned resources; client-owned drafts can often "last write wins" or "client wins on first sync".

### 6.4 Conflict Resolution Strategies

- **Last-write-wins (LWW)**: Newest timestamp wins; simple but can drop intentional edits.
- **Server wins**: After sync, server state overwrites client; use when server is authority (e.g. cart total recomputed by server).
- **Client wins**: Client overwrites server for that field/entity; use for draft or clearly client-owned data.
- **Merge**: Combine both (e.g. union of cart items, merge comment text); requires defined rules and sometimes user intervention.
- **User resolution**: Present conflict to user (e.g. "Server has X, you have Y; choose one"); use for high-stakes or rare cases.
- **Mobile**: Prefer server wins for pricing and inventory; LWW or merge for simple fields (e.g. quantity); user resolution for critical conflicts (e.g. payment).

### 6.5 Idempotency & Deduplication

- **Idempotency keys**: Every mutating request carries a key; server deduplicates and returns same result for same key.
- **Deduplication**: Server ignores duplicate events (e.g. same like, same add-to-cart) by key or by business rule.
- **Mobile**: Client generates one key per user action and retries with same key; avoids duplicate likes, double add-to-cart.

### 6.6 Partial Sync & Deltas

- **Full sync**: Replace local copy with server snapshot; simple but heavy for large datasets.
- **Delta sync**: Only changed entities or fields since last sync token; reduces payload and time.
- **Sync token**: Server returns cursor/version; client sends it next time to get only changes.
- **Mobile**: Prefer delta for feed and cart after initial load; full sync only on "reset" or after long offline.

### Diagram: Sync flow and conflict resolution (Section 6)

```mermaid
flowchart TB
  Offline[User offline action] --> Queue[Pending write queue]
  Queue --> Persist[Persist to disk]
  Network[Network restored] --> Pull[Pull server state]
  Network --> PushPending[Push pending ops]
  PushPending --> Server[Server]
  Server --> Conflict{Conflict?}
  Conflict --> |No| Apply[Apply and update client]
  Conflict --> |Yes| Resolve[Resolve: LWW or server wins or merge]
  Resolve --> Apply
  Apply --> ClearQueue[Clear queue item]
```

```mermaid
flowchart TB
  Detect[Conflict detected] --> Strategy{Resolution strategy}
  Strategy --> LWW[Last-write-wins]
  Strategy --> ServerWins[Server wins]
  Strategy --> ClientWins[Client wins]
  Strategy --> Merge[Merge]
  Strategy --> User[User resolution]
  LWW --> Simple[Simple, may drop edits]
  ServerWins --> Auth[Server is authority e.g. cart total]
  Merge --> Rules[Define merge rules]
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **Direction** | Pull (feed), push (new posts); client pushes likes/comments | Server→client only (delivery) | Bidirectional: client pushes cart changes; server pushes price/inventory updates |
| **Pending queue** | Likes, comments (offline) | N/A | Add/update/remove item; apply promo |
| **Conflict** | Rare (like is additive); LWW or server count | N/A | Quantity, promo: server wins or merge; item list: merge by item ID |
| **Resolution** | Server count of likes is truth | N/A | Server recomputes total; client updates UI from response |
| **Sync trigger** | On open, pull-to-refresh, push "new posts" | On delivery (push) | On open, on network restore, after each change (debounced) |
| **Delta** | Cursor-based feed; delta for "new since X" | N/A | Delta cart: only changed line items since last sync |

---

## Section 7: Real-Time & Push

### Goals

- Deliver updates to the device in a timely way (notifications, in-app updates).
- Choose the right channel (push, pull, long-poll, WebSocket) and handle reliability and ordering where needed.

### 7.1 Channels

- **Push (FCM/APNs)**: Server sends to device via platform; works when app is killed or background; best for notifications and "wake up" signals.
- **WebSocket (or long-poll)**: Persistent connection when app is foreground; low latency for in-app updates (e.g. live feed, chat).
- **Pull**: Client polls; simple but delayed and battery cost; use as fallback or for low-frequency updates.
- **Mobile**: Use push for alerts and invalidation hints; use WebSocket only when app is active and low-latency is required.

### 7.2 Push: Registration & Targeting

- **Device token**: Client gets FCM/APNs token; sends to backend; backend stores user/device mapping.
- **Targeting**: Per user, per topic, or per segment; backend resolves to list of tokens and calls FCM/APNs.
- **Multi-device**: One user, many tokens; decide policy (notify all devices vs last active vs user preference).
- **Mobile**: Re-register token on reinstall and when token refreshes; handle token invalidation (e.g. user uninstalls).

### 7.3 Push: Payload & Priority

- **Payload**: Data-only (app handles UI) vs notification (OS shows banner); size limits (e.g. 4KB).
- **Priority**: High (deliver immediately) vs normal (batch); use high for critical (e.g. payment confirmation).
- **Collapse**: Collapse key so only latest of a type is shown (e.g. "3 new messages" instead of 3 separate).
- **Mobile**: Prefer data payload when app needs to update UI or sync; use notification payload for alert when app is background/killed.

### 7.4 Reliability & Ordering

- **At-least-once**: Platform retries; client may get duplicate; dedupe by message ID or idempotency.
- **Ordering**: FCM/APNs do not guarantee order; use sequence numbers or timestamps in payload if order matters; client can reorder.
- **Delivery receipt**: Client acks to backend (optional); backend can retry or mark delivered.
- **Mobile**: Store last processed message ID; ignore older; show "updated" state from server on open if needed.

### 7.5 In-App Real-Time (WebSocket / SSE)

- **When**: Live feed, typing indicators, live cart (e.g. "someone else updated cart").
- **Connection**: Establish on foreground; close or throttle on background; reconnect with backoff.
- **Messages**: Subscribe to channels (e.g. user, cart ID); server pushes events; client applies to local state.
- **Mobile**: Reconnect on network change; tolerate reconnection delay; show cached state until update arrives.

### 7.6 Battery & Rate Limits

- **Battery**: Avoid polling; use push; batch non-urgent updates.
- **Platform limits**: Throttling by OS for background and notifications; design for "best effort" beyond critical path.
- **Backend**: Rate limit outbound push per user/device to avoid abuse and cost.

### Diagram: Push delivery flow and channel choice (Section 7)

```mermaid
sequenceDiagram
  participant Backend
  participant FCM
  participant Device
  Backend->>FCM: Send message + device token
  FCM->>Device: Deliver "app in background or killed"
  Device->>Device: Show notification or wake app
  optional Client ack
  Device->>Backend: Ack delivery "optional"
```

```mermaid
flowchart TB
  subgraph channels [Channel choice]
    Push[Push FCM or APNs]
    WS[WebSocket]
    Pull[Pull poll]
  end
  Push --> |"App killed or background"| Notif[Notifications]
  WS --> |"App foreground, low latency"| Live[Live feed or cart]
  Pull --> |"Fallback, battery cost"| LowFreq[Low-frequency updates]
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **Channel** | Push for "new posts"; optional WebSocket for live feed | Push (FCM/APNs) for delivery | Push for "cart updated" (e.g. price change); optional WebSocket for shared cart |
| **Targeting** | Per user (or feed topic) | Per user, segment, or campaign | Per user (cart owner) |
| **Payload** | Data: "invalidate feed" or "new post IDs" | Notification + data (deep link, message ID) | Data: "cart changed" or full delta |
| **Reliability** | Best effort; client refetches feed on open | At-least-once; dedupe by message ID | At-least-once for critical (e.g. order confirmed); dedupe by event ID |
| **Ordering** | Optional sequence for "new posts" order | Not required for notifications | Required for cart updates (sequence or version) |
| **In-app** | WebSocket for live new items in foreground | N/A | WebSocket for shared cart or price updates |

---

## Section 8: Security & Identity

### Goals

- Authenticate the user and device; authorize actions per resource.
- Protect data in transit and at rest; avoid leaking tokens and PII.

### 8.1 Authentication

- **Tokens**: Access token (short-lived, e.g. 15 min) + refresh token (long-lived, stored securely); client uses access token per request; refreshes when 401.
- **Storage**: Keychain/Keystore for refresh token; avoid plain text in app storage.
- **Session**: Server maps token to user/session; invalidate on logout or compromise.
- **Mobile**: Use platform secure storage; clear tokens on logout; handle token expiry during offline (queue requests and retry after refresh when online).

### 8.2 Authorization

- **Model**: RBAC or resource-based (e.g. "user can edit own cart"); enforce on every API call.
- **Scopes**: Optional OAuth scopes for fine-grained permission (e.g. read_feed, write_cart).
- **Mobile**: Assume client can be tampered; never trust client for "can do X"; server always authorizes.

### 8.3 Transport Security

- **TLS**: All traffic over HTTPS; certificate pinning optional for high-security apps (mitigate MITM).
- **Pinning**: Pin server certificate or public key; handle rotation and fallback to avoid lockout.
- **Mobile**: Enforce TLS 1.2+; consider pinning for payment or health data; plan pin update via app update or config.

### 8.4 Data at Rest (Client)

- **Sensitive data**: Encrypt in local DB or key-value store (e.g. SQLite with encryption, or encrypt values before write).
- **Minimize**: Don't store PII or tokens longer than needed; clear on logout.
- **Mobile**: Use encrypted shared prefs / keychain for tokens; consider full-disk encryption as baseline (OS).

### 8.5 Request Signing & Integrity

- **Signing**: For critical operations (e.g. payment), sign request body with client-held key; server verifies.
- **Replay**: Combine with nonce or timestamp to prevent replay; server checks one-time use or window.
- **Mobile**: Use only when required by compliance or risk; adds complexity.

### Diagram: Auth flow and transport (Section 8)

```mermaid
sequenceDiagram
  participant User
  participant App
  participant API
  participant Auth
  User->>App: Login
  App->>Auth: Credentials
  Auth->>App: Access token + refresh token
  App->>App: Store refresh in Keychain
  loop Each API call
    App->>API: Request + Authorization header
    alt Token valid
      API-->>App: 200 response
    else 401
      API-->>App: 401
      App->>Auth: Refresh token
      Auth-->>App: New access token
      App->>API: Retry with new token
    end
  end
```

```mermaid
flowchart LR
  App[App] --> TLS[TLS HTTPS]
  TLS --> API[Backend API]
  subgraph optional [Optional for high security]
    Pin[Certificate pinning]
    TLS --> Pin
  end
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **Auth** | Access + refresh; token in memory, refresh in keychain | Same; device token tied to user session | Same; strict for checkout (re-auth for payment if needed) |
| **Authorization** | User sees own feed; can like/comment per policy | User receives only own notifications; backend filters by user | User can edit only own cart; checkout requires valid user |
| **Transport** | TLS; optional pinning | TLS for API; FCM/APNs use platform security | TLS + pinning recommended for payment step |
| **At rest** | Cache feed (non-sensitive); no tokens in cache | Notification content may be sensitive; encrypt if stored | Cart may have PII (address); encrypt local cart if stored |
| **Signing** | Not required for feed | Not required | Optional for checkout confirmation |

---

## Section 9: Performance & Reliability

### Goals

- Meet latency and throughput targets; minimize battery and bandwidth.
- Handle failures gracefully with retries, backoff, and clear user feedback.

### 9.1 Latency Budgets

- **End-to-end**: Allocate time across client (render, local DB), network, and server (e.g. 2s total → 200ms client, 1.2s network, 600ms server).
- **Critical path**: Identify blocking path (e.g. feed first paint, add-to-cart response); optimize and monitor.
- **Mobile**: Assume slow network (3G) and cold start; use caching and optimistic UI to stay within budget.

### 9.2 Retries & Backoff

- **When**: Transient errors (5xx, timeout, connection reset); not for 4xx (except 429 with Retry-After).
- **Policy**: Exponential backoff (e.g. 1s, 2s, 4s); max retries (e.g. 3); jitter to avoid thundering herd.
- **Idempotency**: All retried writes must use same idempotency key.
- **Mobile**: Retry in background for pending queue; show "syncing" or "retry later" after max retries.

### 9.3 Timeouts

- **Client**: Set connect and read timeouts (e.g. 10s connect, 30s read); avoid hanging.
- **Server**: Timeout downstream calls and return 504 or retriable error.
- **Mobile**: Shorter timeouts on cellular; consider different values for WiFi vs cellular.

### 9.4 Circuit Breaker (Client)

- **Purpose**: Stop calling a failing service after N failures; fail fast and optionally fall back to cache or offline.
- **States**: Closed (normal) → Open (fail fast) → Half-open (probe); open after threshold, half-open after cooldown.
- **Mobile**: Use for API client; in open state show cached data or "try again later".

### 9.5 Battery & Bandwidth

- **Battery**: Prefer push over poll; batch requests; avoid wake locks and unnecessary background work.
- **Bandwidth**: Compress responses; delta sync; avoid large payloads; respect "data saver" or low-data mode if exposed by OS.
- **Mobile**: Monitor battery impact in QA; set limits on background sync frequency.

### 9.6 Degradation & Fallbacks

- **Graceful degradation**: Reduce features when slow or offline (e.g. hide recommendations, show cached only).
- **Fallback**: If feed API fails, show cached feed and "couldn't refresh"; if cart sync fails, show local cart and "sync when online".
- **Mobile**: Always have a fallback UI; never infinite spinner without message or retry.

### Diagram: Circuit breaker and retry (Section 9)

```mermaid
stateDiagram-v2
  [*] --> Closed: Initial
  Closed --> Open: N failures
  Open --> HalfOpen: After cooldown
  HalfOpen --> Closed: Success
  HalfOpen --> Open: Failure
  Closed --> Closed: Success resets count
```

```mermaid
flowchart LR
  Request[API request] --> Result{Result}
  Result --> |Success| Done[Done]
  Result --> |Retriable 5xx timeout| Backoff[Exponential backoff]
  Backoff --> Retry[Retry with same idempotency key]
  Retry --> Result
  Result --> |4xx or max retries| Fallback[Show fallback or cache]
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **Latency** | First screen &lt; 2s; cache first then refresh | Delivery &lt; 30s for critical | Add to cart &lt; 500ms; checkout step &lt; 2s |
| **Retry** | Retry feed fetch 2–3x; retry like with idempotency | Backend retries FCM/APNs per platform policy | Retry add/update with idempotency; checkout with caution (payment) |
| **Timeout** | 15s feed; 5s like | N/A (push is fire-and-forget from client view) | 10s cart; 30s checkout |
| **Circuit breaker** | Open after repeated feed failure; show cache | N/A | Open after cart API failure; show local cart |
| **Fallback** | Cached feed + "pull to refresh" | Show last known notifications | Local cart + "sync when online"; block checkout if cart sync failed |
| **Battery** | No polling; push to refresh; batch likes if offline | Rely on platform delivery | Batch cart sync on network restore |

---

## Section 10: Observability & Operations

### Goals

- Understand system behavior in production: errors, latency, and business metrics.
- Enable debugging and incident response with logs, traces, and alerts.

### 10.1 Logging

- **What**: Request/response (sanitized), errors, key business events (e.g. cart updated, order placed).
- **Levels**: Error, warn, info, debug; reduce verbosity in production.
- **PII**: Never log tokens, full PII; redact or hash; comply with policy.
- **Mobile**: Log to local file or send to backend in batches; include device ID, app version, and correlation ID for support.

### 10.2 Metrics

- **Client**: Screen load time, API latency per endpoint, error rate, sync success rate, cache hit rate.
- **Server**: QPS, latency (p50/p95/p99), error rate, queue depth (sync, push).
- **Business**: Feed impressions, push delivery/open rate, cart add/checkout conversion.
- **Mobile**: Sample to limit volume; aggregate and send periodically; respect user privacy and consent.

### 10.3 Tracing & Correlation

- **Correlation ID**: One ID per request chain (client generates or first server); propagate to all services and logs.
- **Trace**: Span per service/call; parent-child for nested calls; use for debugging slow flows.
- **Mobile**: Send correlation ID with every request; include in crash reports and support tickets.

### 10.4 Alerts

- **What**: Error rate &gt; threshold, latency &gt; SLO, delivery rate (push) &lt; target, sync failure rate.
- **Action**: Page on critical; ticket or Slack on warning; runbook for each alert.
- **Mobile**: Backend alerts on API and delivery; client-side metrics can trigger alerts on aggregate (e.g. crash rate spike).

### 10.5 Debugging & Support

- **Debug mode**: Extra logs, mock or staging backend; never in production default.
- **Support**: User ID, device, app version, last request ID; ability to fetch server-side logs by correlation ID.
- **Reproducibility**: Log enough context (sanitized) to reproduce issues; feature flags and version for A/B and rollback.
- **Mobile**: In-app "send debug info" or attach logs to support ticket; symbolicate crashes.

### Diagram: Observability pipeline (Section 10)

```mermaid
flowchart TB
  subgraph client [Client]
    App[App]
    App --> Logs[Logs]
    App --> Metrics[Metrics]
    App --> Trace[Correlation ID]
  end
  Logs --> Batch[Batch send]
  Metrics --> Batch
  Trace --> EveryRequest[Every API request]
  Batch --> Backend[Backend]
  EveryRequest --> Backend
  Backend --> Aggregate[Aggregate and store]
  Aggregate --> Alerts[Alerts]
  Aggregate --> Dashboards[Dashboards]
  Aggregate --> Debug[Debug by correlation ID]
```

```mermaid
flowchart LR
  subgraph what [What to observe]
    L[Logs]
    M[Metrics]
    T[Traces]
  end
  L --> Errors[Errors and events]
  M --> Latency[Latency and rate]
  M --> Business[Conversion and delivery]
  T --> RequestChain[Request chain]
```

### Applied to: Feed | Push | Cart

| Dimension | Social Feed | Push Notifications | Checkout Cart |
|-----------|-------------|--------------------|---------------|
| **Logs** | Feed request, cursor, item count; like/comment with post ID (no PII) | Send/delivery/ack events; message ID, device ID | Cart ID, item count, checkout step; no payment details |
| **Metrics** | Feed load latency, cache hit, like error rate | Delivery rate, open rate, ack rate, failure by platform | Cart API latency, sync success, checkout start/complete |
| **Tracing** | Correlation ID on feed and like requests | Correlation ID on send and delivery callback | Correlation ID on cart and checkout |
| **Alerts** | Feed p99 &gt; 3s; error rate &gt; 1% | Delivery rate &lt; 95%; spike in failures | Cart sync failure rate; checkout error rate |
| **Debug** | Staging feed endpoint; log cursor and count | Test message to device; delivery log | Staging cart; test payment; log cart state |

---

## Interview walkthrough: Design a mobile system for a Facebook-style post listing

This section is what you would draw and explain on a **whiteboard** when the interviewer says: *"Design a mobile system for a Facebook post listing."* Each step is one whiteboard diagram plus what to say. Use the framework from the sections above, but here everything is **concrete** for this one problem.

---

### What you’d say first (clarify scope)

Before drawing, clarify in 1–2 minutes:

- **Scope**: Just the feed (list of posts) or also create post, stories, reels? → Assume: **feed listing + like/comment** for this design.
- **Scale**: Order of magnitude (e.g. 100M DAU, 10K posts/sec read)?
- **Offline**: Should the feed work offline? → Assume: **yes** — show cached feed, queue likes, sync when online.
- **Real-time**: Should new posts appear without pull-to-refresh? → Assume: **push to invalidate or “new posts” banner**, then user refreshes.

Then: *"I’ll start with the high-level architecture, then the flow when the user opens the app, then API and data model, then offline and push."*

---

### Whiteboard step 1: High-level architecture

**What you draw:** Big boxes — Mobile App, API, Feed Service, Cache, DB. No low-level detail yet.

![High-level architecture: Mobile App, API Gateway, Feed Service, Redis, Post DB with arrows](diagrams/mobile-feed-architecture.png)

```mermaid
flowchart LR
  subgraph client [Mobile client]
    App[Mobile App]
  end
  subgraph backend [Backend]
    API[API Gateway]
    Feed[Feed Service]
    Cache[Redis Cache]
    DB[(Post DB)]
  end
  App <-->|HTTPS| API
  API --> Feed
  Feed --> Cache
  Feed --> DB
  Cache --> DB
```

**What you’d say:**  
*"The mobile app talks to an API gateway over HTTPS. The gateway routes to a Feed Service, which builds the timeline. The Feed Service reads from a cache — Redis — for hot data, and from the Post DB. Posts and user data live in the DB; the cache holds pre-ranked feed pages or hot posts to reduce DB load."*

---

### Whiteboard step 2: What happens when the user opens the app (first screen)

**What you draw:** A sequence or flow: open app → read from local cache first → call API → merge/store → show UI.

![Open app flow: User opens app → Read local cache → Show feed → Call API → Store → Update UI](diagrams/mobile-feed-open-flow.png)

```mermaid
sequenceDiagram
  participant User
  participant App
  participant LocalDB
  participant API
  participant FeedService
  User->>App: Opens app
  App->>LocalDB: Read cached feed
  LocalDB-->>App: Cached posts if any
  App->>User: Show feed immediately "from cache"
  App->>API: GET /feed?limit=20
  API->>FeedService: Build feed
  FeedService-->>API: Ranked posts
  API-->>App: Feed page 1
  App->>LocalDB: Store and replace cache
  App->>User: Update UI "fresh data"
```

**What you’d say:**  
*"On open, we read from local storage first so the user sees something immediately. In parallel we call GET /feed. When the response comes back we update local storage and the UI. So it’s stale-while-revalidate: show cache first, then refresh."*

---

### Whiteboard step 3: Feed API and data model (one box per concept)

**What you draw:** One box for the main endpoint and one for “what a Post looks like”.

```mermaid
flowchart TB
  subgraph api [Feed API]
    GET["GET /v1/feed?cursor=...&limit=20"]
  end
  subgraph response [Response]
    Data["data: list of Post"]
    Meta["meta: next_cursor"]
  end
  GET --> Data
  GET --> Meta
  subgraph post [Post entity]
    id[post_id]
    author[author_id, name, avatar]
    content[text, media_urls]
    likes[like_count]
    comments[comment_count]
    ts[created_at]
  end
  Data --> post
```

**What you’d say:**  
*"The main read is GET /v1/feed with a cursor and limit — cursor-based so the list is stable under new posts. Response has a list of Post objects and a next_cursor for the next page. Each Post has id, author info, content, like and comment counts, and timestamp. We own this schema on the server; the client caches it as-is in local DB."*

---

### Whiteboard step 4: Scrolling and pagination (cursor)

**What you draw:** A simple flow: “user scrolls to bottom” → “request next page with cursor” → “append to list”.

```mermaid
flowchart LR
  Scroll[User scrolls to bottom] --> Req[GET /feed?cursor=abc123&limit=20]
  Req --> Append[Append to list]
  Append --> More{More?}
  More -->|yes| Scroll
  More -->|no| End[Show end]
```

**What you’d say:**  
*"We use cursor-based pagination. When the user scrolls to the bottom we send the last cursor we got; the server returns the next 20 posts and a new cursor. We append to the list. Cursor is opaque — e.g. timestamp plus post ID — so we don’t skip or duplicate items when new posts are added at the top."*

---

### Whiteboard step 5: Like a post (idempotency)

**What you draw:** One request flow and a note: “same Idempotency-Key on retry = no double like”.

```mermaid
sequenceDiagram
  participant App
  participant API
  participant LikeService
  App->>API: POST /posts/:id/like with Idempotency-Key
  API->>LikeService: Like "dedup by key"
  LikeService->>LikeService: Store key → result "24h TTL"
  LikeService-->>API: 200 + updated like_count
  API-->>App: 200
  Note over App: If retry "same key"
  API-->>App: 200 "same result, no duplicate like"
```

**What you’d say:**  
*"Like is a POST with an Idempotency-Key — e.g. a UUID per tap. The server stores key → response for 24 hours. If the client retries after a timeout, same key returns the same response and we don’t double-count the like. We return the updated like_count so the client can update the UI without refetching the whole feed."*

---

### Whiteboard step 6: Offline — cache + pending queue

**What you draw:** Two boxes: “Local feed cache” and “Pending queue for likes”. Then: “when online → flush queue”.

```mermaid
flowchart TB
  subgraph offline [When offline]
    Read[Read feed from local DB]
    Like[User taps like]
    Queue[Add to pending queue "post_id + idempotency_key"]
  end
  Read --> Show[Show cached feed]
  Like --> Queue
  subgraph online [When back online]
    Sync[Process pending queue]
    API[POST like for each]
    Update[Update local cache when 200]
  end
  Queue -.->|"network restored"| Sync
  Sync --> API
  API --> Update
```

**What you’d say:**  
*"When offline we serve feed from local DB. If the user likes a post we don’t call the API; we append to a pending queue with post_id and an idempotency key. When we’re back online we process the queue: for each item we POST like with that key, and on success we update local state and remove from the queue. So we never lose a like and we don’t double-count thanks to idempotency."*

---

### Whiteboard step 7: New posts — push to refresh / invalidate

**What you draw:** Server sends push → app invalidates cache or shows “new posts” → user pulls to refresh.

```mermaid
flowchart LR
  Backend[Backend] -->|Push "new_posts"| Device[Device]
  Device --> Invalidate[Invalidate feed cache or set flag]
  Invalidate --> Banner[Show "New posts" banner]
  User[User taps banner or pull] --> Fetch[GET /feed from start]
  Fetch --> Update[Replace cache and list]
```

**What you’d say:**  
*"We don’t push the full feed. We push a lightweight message like ‘new_posts’ or a count. The app invalidates the feed cache or sets a flag and shows a ‘New posts’ banner. When the user taps it or pull-to-refreshes we call GET /feed from the beginning and replace the list. That keeps the payload small and avoids ordering issues."*

---

### Whiteboard step 8: Caching layers (end-to-end)

**What you draw:** A vertical stack: Device → API → Redis → DB, with one line each.

![Caching layers: Mobile App → Local DB → API/Redis → Post Database](diagrams/mobile-feed-cache-layers.png)

```mermaid
flowchart TB
  App[Mobile App]
  LocalCache[Local DB "feed cache"]
  API[API Gateway]
  Redis[Redis "ranked feed or hot posts"]
  DB[(Post DB)]
  App --> LocalCache
  App --> API
  API --> Redis
  API --> DB
  Redis --> DB
  LocalCache -.->|"survives kill"| App
```

**What you’d say:**  
*"On the device we have a local DB for the feed so we can show it offline and on next launch. On the backend the Feed Service checks Redis for a precomputed feed slice for this user; on miss it builds from DB and warms Redis. So we have two cache layers: client for latency and offline, server for reducing DB load."*

---

### How this maps to the framework

| Framework step | What you did on the whiteboard |
|----------------|---------------------------------|
| 1. Requirements | Clarified scope: feed listing + like, offline, push for new posts. |
| 2. Data model | Post entity; server owns posts and counts; client caches. |
| 3. API | GET /feed with cursor and limit; POST like with Idempotency-Key. |
| 4. Client state | Local DB = cache; pending queue for offline likes. |
| 5. Caching | Stale-while-revalidate; client DB + Redis; invalidation via push. |
| 6. Sync | Pending queue flushed when online; idempotency avoids duplicate likes. |
| 7. Real-time / push | Lightweight push to invalidate or show “new posts”; full data on refresh. |
| 8–10 | Auth on every request; timeouts and retries; correlation ID and metrics. |

You can use this same flow for other problems (e.g. push notifications, checkout cart) by replacing “post listing” with the main entity and drawing the same kinds of diagrams: high-level boxes → open flow → API + model → key write (with idempotency) → offline queue → push/invalidate.

---

## Summary: Framework Checklist

### One-page interview diagram

Use this to tell the story in an interview: "I start with requirements, then lock the data model and ownership, then design the API contract…" and so on.

```mermaid
flowchart TB
  R[1. Requirements and scope]
  D[2. Data model and ownership]
  A[3. API design and contracts]
  C[4. Client architecture and state]
  Cache[5. Caching and freshness]
  Sync[6. Sync offline conflict resolution]
  Push[7. Real-time and push]
  Sec[8. Security and identity]
  Perf[9. Performance and reliability]
  Obs[10. Observability and operations]
  R --> D --> A --> C --> Cache --> Sync --> Push --> Sec --> Perf --> Obs
```

Use this checklist for any new mobile system design:

1. **Requirements & scope**: Functional/NFRs, scale, success metrics, mobile constraints; apply to your system.
2. **Data model & ownership**: Entities, client vs server ownership, consistency, IDs and idempotency.
3. **API design & contracts**: Protocol, pagination, versioning, idempotency, rate limits.
4. **Client architecture & state**: Server/UI/pending state, SSOT, persistence, offline vs online-first, lifecycle.
5. **Caching & freshness**: What/where to cache, TTL vs invalidation, eviction, write-through vs write-behind.
6. **Sync, offline & conflict resolution**: Sync direction, pending queue, conflict detection and resolution, deltas.
7. **Real-time & push**: Channel choice, push registration and targeting, reliability, ordering, battery.
8. **Security & identity**: Auth tokens, authorization, TLS/pinning, data at rest.
9. **Performance & reliability**: Latency budget, retries, timeouts, circuit breaker, fallbacks, battery/bandwidth.
10. **Observability & operations**: Logging, metrics, tracing, alerts, debugging and support.

For each section, document your decisions and map them to the three examples (Feed, Push, Cart) to keep the framework common and reusable.
