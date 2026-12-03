# VYRO Platform Foundation

## Product scope
VYRO is a bilingual (Arabic RTL / English LTR) social platform for web, Android, and iOS. The approved product scope includes AI-assisted creation, short video, live rooms, marketplace listings, voice/video communication, creator tools, and casual games.

## Current repository baseline
The current `main` branch is a responsive Arabic PWA prototype hosted on GitHub Pages. It contains a local-first feed UI and Supabase client/auth integration scaffolding. The repository README explicitly notes that shared cloud feed synchronization, media upload, real messaging, and native mobile apps are not complete. Do not describe those features as live until their providers, policies, and end-to-end tests are in place.

## Architecture decision
- **Web:** keep the existing PWA online during migration; move the production web app toward Next.js + TypeScript for routing, public profile/post pages, and admin surfaces.
- **Mobile:** Expo + React Native + TypeScript for Android and iOS, with platform-specific camera, notifications, media upload, and deep-link handling.
- **Backend:** Supabase Postgres, Auth, Storage, Realtime, and Edge Functions. Postgres is the source of truth.
- **Security:** enable Row Level Security on every user-facing table; use server/Edge Functions for privileged workflows. Never ship service-role or provider secret keys in browser/mobile bundles.
- **Media:** private/public storage buckets with signed upload/download rules, file-size/type validation, image transforms, and a dedicated video processing/streaming provider adapter.
- **Realtime:** use authorized channels for chat, presence, typing, and live-room events. Persist durable messages in Postgres.
- **AI:** route requests through server-side Edge Functions; enforce per-user quotas, moderation, provider timeouts, and clear disclosure when content is AI-generated.
- **Live/voice:** integrate a dedicated WebRTC provider behind a small adapter interface; do not simulate live rooms with static UI.
- **Payments/marketplace:** begin with listings and safe order records. Add payment processing only after a compliant provider, webhook verification, refunds, and dispute workflows are configured.

## Delivery sequence

### Milestone 0 — Foundation (this branch)
- Add relational schema for media, stories, conversations, live sessions, marketplace, creator analytics, games, and AI task records.
- Document required Supabase setup, storage buckets, secrets, and provider integration boundaries.
- Keep the existing public site working.

### Milestone 1 — Real social core
- Verify Supabase project configuration and email confirmation.
- Apply the base schema and this extension in Supabase SQL Editor.
- Replace local-only feed behavior with authenticated cloud queries.
- Complete profile editing, follow graph, comments, likes, and notification generation.
- Add integration tests for RLS and account ownership.

### Milestone 2 — Media and stories
- Create storage buckets and upload policies.
- Add image/video upload, media processing, captions, story expiry, and reporting.
- Add pagination, moderation queues, and accessibility checks.

### Milestone 3 — Messaging and communication
- Add conversation membership, durable messages, read receipts, presence, and push notifications.
- Integrate a WebRTC provider for voice/video rooms after credentials and usage limits are configured.

### Milestone 4 — Creator, AI, marketplace, games
- Add AI Edge Functions with server-only secrets and quotas.
- Add creator analytics and transparent eligibility rules.
- Add marketplace moderation, order state transitions, and verified payment webhooks before real transactions.
- Add casual games with server-authoritative scoring and abuse prevention.

### Milestone 5 — Mobile and production
- Build Expo Android/iOS clients against the same backend.
- Configure app identifiers, signing, push credentials, deep links, privacy disclosures, crash reporting, backups, monitoring, and load tests.
- Run end-to-end tests on real devices before store release.

## Release gates
A feature is not complete because a screen or button exists. Each feature must have:
1. A real backend operation.
2. Authorization and RLS coverage.
3. Loading, empty, success, and failure states.
4. Input validation and abuse limits.
5. Automated tests for its critical path.
6. A documented external provider dependency, if any.

## Required owner setup
The project owner must create/own the Supabase project and configure email delivery, allowed redirect URLs, storage buckets, and any provider accounts. Keep secret keys in server-side secrets only. Never paste passwords or secret keys into chat or commit them to Git.
