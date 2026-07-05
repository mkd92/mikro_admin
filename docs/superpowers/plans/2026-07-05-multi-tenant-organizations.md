# Multi-Tenant Organizations — Implementation Plan

**Design spec:** `docs/superpowers/specs/2026-07-05-multi-tenant-organizations-design.md`
**Supersedes:** `docs/superpowers/plans/2026-07-05-team-members.md`

**Goal:** Self-service signup, organization creation, multi-org membership with an org switcher, and email-based invites into an org — converting the app from a single hardcoded workspace into a genuine multi-tenant model with org-scoped data access.

**Tech stack:** Flutter/Riverpod/go_router/Supabase (unchanged), Deno for the three new Edge Functions.

**Conventions to follow throughout:**
- `lib/features/<feature>/{<feature>_repository.dart, <feature>_provider.dart, <feature>_screen.dart}` — abstract repository interface + Supabase impl + Riverpod providers + screen, exactly like `lib/features/auth/`.
- Hand-rolled `Fake*Repository` declared locally per test file (no mockito/mocktail).
- `ProviderContainer(overrides: [...])` for provider tests; `Key('...')` + `find.byKey` for widget tests.
- riverpod 3.x gotchas already present in this codebase: use `.future` not `.stream` on `StreamProvider`; `AsyncValue.value` not `.valueOrNull`; `StateProvider` via `flutter_riverpod/legacy.dart`.

---

## Phase 0 — Docs (done as part of this plan's own setup)
- [x] Supersede `2026-07-05-team-members-design.md` and `2026-07-05-team-members.md` with a banner.
- [x] Delete the untracked `2026-07-05-team-members-migration.sql`.
- [x] Author the design spec and this plan doc.

## Phase 1 — Database migration
- [ ] Write `docs/superpowers/specs/2026-07-05-multi-tenant-organizations-migration.sql` per the design spec §3: `organizations`, `organization_members`, `profiles.email` + updated `handle_new_user()` + backfill, `create_organization` RPC, `find_user_id_by_email` RPC, RLS on both new tables, `cheques.organization_id` + updated RLS, `cheque_status_log` updated RLS.
- [ ] Fold the same DDL into `docs/superpowers/specs/schema.sql` so it stays the single current-state source of truth.
- [ ] Manual verification step (no RLS test harness exists in this project): after applying to the Supabase SQL editor, confirm as two different test users that each only sees their own org's `organizations`/`organization_members`/`cheques` rows.

## Phase 2 — Edge Functions (`supabase/functions/`, new directory)
- [ ] `_shared/org_guard.ts`: `requireOrgRole(req, adminClient, organizationId, allowedRoles)`.
- [ ] `_shared/org_guard.test.ts`: missing/invalid JWT, no membership row, wrong role, allowed role.
- [ ] `invite-member/index.ts` + `invite-member/index.test.ts`: non-owner/admin rejection; existing-user branch (direct insert, no invite email); new-user branch (invite + insert); already-a-member-of-this-org rejection; `role: 'owner'` rejection.
- [ ] `remove-member/index.ts` + `remove-member/index.test.ts`: wrong-role rejection; self-removal rejection; target-is-owner rejection; success deletes only the membership row (assert `auth.admin.deleteUser` is never called).
- [ ] `set-member-role/index.ts` + `index.test.ts`: wrong-role rejection; self rejection; target-is-owner rejection; `role: 'owner'` rejection; success path.

## Phase 3 — Shared models
- [ ] `lib/shared/models/organization.dart` + `test/shared/models/organization_test.dart`.
- [ ] `lib/shared/models/organization_membership.dart` (`OrgRole` enum + `OrganizationMembership`) + `test/shared/models/organization_membership_test.dart`.
- [ ] `lib/shared/models/cheque.dart`: add `organizationId`, update `fromJson`/`toJson`/`==`/`hashCode`, update its existing test file.

## Phase 4 — Signup
- [ ] `lib/features/auth/auth_repository.dart`: add `signUp({email, password, fullName})` to the interface and `SupabaseAuthRepository`.
- [ ] `lib/features/auth/auth_provider.dart`: `AuthController.signUp`, mirroring `signIn`.
- [ ] `test/features/auth/auth_provider_test.dart`: add `signUp` to every `FakeAuthRepository` declaration (compile-error otherwise); new success/error test cases.
- [ ] `lib/features/auth/signup_screen.dart` + `test/features/auth/signup_screen_test.dart`: fields, password-mismatch inline error, submit calls controller.
- [ ] `lib/features/auth/login_screen.dart`: add a "Need an account? Sign up" link.
- [ ] `lib/core/router.dart`: `authRedirect` treats `/login` or `/signup` as the public-while-logged-out set.
- [ ] `test/core/router_test.dart`: anonymous can reach `/signup`; logged-in redirected away from it to `/`.
- [ ] Manual check: confirm the Supabase project's "Confirm email" auth setting matches the intended sign-up → land-in-app UX.

## Phase 5 — Organizations feature
- [ ] `lib/features/organizations/organizations_repository.dart`: `OrganizationsRepository` interface (`fetchMyMemberships`, `createOrganization`, `fetchOrgMembers`, `inviteMember`, `removeMember`, `setMemberRole`) + `SupabaseOrganizationsRepository`.
- [ ] `lib/features/organizations/organizations_provider.dart`: `myOrganizationsProvider`, `selectedOrganizationIdProvider`, `currentOrganizationIdProvider`, `myRoleInCurrentOrgProvider`, `OrganizationsController`.
- [ ] `test/features/organizations/organizations_provider_test.dart`: `FakeOrganizationsRepository`; empty/non-empty memberships; `currentOrganizationIdProvider` fallback-to-first vs explicit selection; `myRoleInCurrentOrgProvider` per org.
- [ ] `lib/features/organizations/create_organization_screen.dart` + `test/.../create_organization_screen_test.dart`: submit name, inline error on failure.
- [ ] `lib/shared/widgets/org_gate.dart` + `test/shared/widgets/org_gate_test.dart`: renders create-org screen when empty, spinner while loading, `child` when non-empty.
- [ ] `lib/shared/widgets/app_shell.dart`: org switcher in `_TopBar`; conditional "Members" item in `_Sidebar` gated on `myRoleInCurrentOrgProvider != OrgRole.member`.
- [ ] `test/shared/widgets/app_shell_test.dart`: extend for the switcher and conditional nav item.

## Phase 6 — Members feature
- [ ] `lib/features/members/members_repository.dart` + `members_provider.dart`: thin wrappers over `OrganizationsRepository`, scoped by `currentOrganizationIdProvider`.
- [ ] `test/features/members/members_provider_test.dart`.
- [ ] `lib/features/members/members_screen.dart`: non-admin empty state (repository never called); admin/owner table with invite/remove/promote, no actions on own row or any owner row.
- [ ] `test/features/members/members_screen_test.dart`.
- [ ] `lib/features/auth/accept_invite_screen.dart` + `test/features/auth/accept_invite_screen_test.dart`.

## Phase 7 — Router wiring
- [ ] `lib/main.dart`: add `/signup`, `/accept-invite` (standalone); `/organizations/new`, `/members` (shell + `OrgGate`); wrap `/`'s shell content in `OrgGate`.
- [ ] `test/main_smoke_test.dart`: extend for the new redirect/gate paths if practical.

## Phase 8 — Full test pass
- [ ] `flutter test` green across everything above.
- [ ] `flutter analyze` clean.
- [ ] Deno tests green for all three Edge Functions.

## Phase 9 — Seed data
- [ ] Regenerate `docs/superpowers/specs/seed.sql`: one `organizations` row, `organization_members` rows for the two demo profiles, `organization_id` populated on all 15 demo `cheques` rows (required before Phase 1's `NOT NULL` constraint applies).

## End-to-end manual verification
1. Sign up a new user → lands on create-org screen (zero memberships).
2. Create an org → lands in the dashboard, org switcher shows one entry.
3. Invite a brand-new email → they receive an invite link, set a password, land in the same org as `member`.
4. Owner promotes them to `admin` via Members screen → they now see the Members nav item themselves.
5. Invite an email that already has an account (in a different org) → confirm no email is sent, they're added directly, and they see the new org in their switcher on next login.
