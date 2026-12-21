# Restricted parent approval read — implementation handoff

**PROPOSAL ONLY · NOT DEPLOYED · NOT YET A REVIEWED BACKEND ENDPOINT**

December 12, 2026. Target: `czddjigvnliclcjyxqoc`. Backend owner: **Homey-iPhone**, existing `supabase/review/weekly-tasks-shared-hub/` package. Homey-iPad contains the gated caller/DTO and this handoff, not another SQL package, migration or approval engine. No SQL was executed for this task.

## Existing boundary

The prepared restricted role may call `unlock_home_admin_v2`, `lock_home_admin_session` and the existing six-argument `review_chore_submission_with_admin_session`. It has no ordinary pending-approval/table/profile grants. `get_household_hub_week` does not expose submission IDs. The completion capability has no parental review authority.

The iPhone implementation must reuse `homey_hub_private.live_auth_session`, enabled principal registry/Home resolution, `require_actor`, `validate_home_admin_session` and existing Chores status/membership semantics. Do not duplicate the approval/points engine or expand ordinary table grants to unblock the UI.

## Proposed exact RPC

```sql
-- Signature proposal, not executable deployment SQL:
public.get_household_hub_parent_approvals(
    requested_session_token text,
    requested_page_size integer,
    requested_after_submitted_at timestamptz,
    requested_after_submission_id uuid
) returns jsonb
```

All arguments required; no overload/default. First page explicitly sends both cursor values NULL. Later pages send both values from the previous `next_cursor`, without reformatting timestamp precision. Server rejects a partial cursor, page size outside **1…50**, invalid/empty token and invalid cursor. The iPad always requests **25**, holds at most **200** rows and requests subsequent pages explicitly. At that bound it shows a limit message and requires review/refresh, rather than claiming the whole queue was loaded. A single decoded page is limited to 512 KiB on the client; backend should enforce a comparable bounded response/fail explicitly if source data is oversized.

There is **no caller-supplied Home, parent user/role, assignee filter, completion capability, raw photo path or arbitrary query selector**. The token is the server-issued parent PIN session token, not the device completion capability.

## Authorization requirements, every page

1. Require a genuine live issued Auth session (`auth.sessions`), exact restricted JWT role and enabled registered device principal. Resolve **one enrolled Home from the registry**, never the client.
2. Reuse `require_actor(resolved_home)` so current requester membership, enabled registry and the actual device authorizer's current Owner/Admin membership are checked/locked according to Phase 3B. Missing/removed/revoked devices never regain ordinary authenticated authority.
3. Call `validate_home_admin_session(resolved_home, requested_session_token, requested_touch := false)`. Require current requester/session/Home binding, unexpired/unrevoked token, and the actual current parent Owner/Admin membership. Do not trust a client parent ID, local unlocked state or cached role. Failure must return permission denial, never an empty “authorized” queue.
4. Validate the PIN session before selecting/counting private submissions. A completion capability supplied in the parent-token field must fail against the parent-session hash namespace. No anonymous/PUBLIC/ordinary authenticated shortcut is allowed.
5. Return only this Home's current pending submissions for current member assignees, joined by `submission.submitted_by = occurrence_assignee.user_id` and matching occurrence/Home. Restrict to the existing assigned `single`/`everyone` family-hub lifecycle; exclude unsupported Open/any-assignee work and orphan/removed-member records. Include **task and chore** with explicit `item_type`; no inference or historical metadata conversion. Ordinary personal-account approvals remain responsible for other supported workflows.
6. Require `submission.status = pending`, matching personal assignment `awaiting_approval`, approval-required snapshot and the current pending attempt according to the existing review engine. Preserve distinct submission/occurrence/person identities; do not collapse children or scheduled dates. Use existing original submission IDs/timestamps and snapshot title/points/photo/approval requirements. Never derive a review ID from a week-row index.
7. Preserve server authorization/revocation lock ordering and race semantics from Phase 3B. Client cancellation cannot undo committed operations. Concurrent review may make a displayed row stale; the existing review RPC must recheck pending state under its established locks and award once.

Backend implementation should use the package's reviewed definer/search-path/fully-qualified-object conventions. Revoke PUBLIC/anon/ordinary authenticated execution and grant this function only to `homey_household_hub`; no additional general table/schema/private-helper grants. Inspect all inherited/Data API exposure. Update the original package generator, explicit API allowlist, version/upgrade/preflight/verification/containment plans and hashes deliberately; adding this RPC can otherwise fail the Phase 3B closed allowlist. Do not weaken that guard or regenerate captured baselines to hide drift.

## JSON v1 — exact keys and types

```json
{
  "contract_version": 1,
  "home_id": "UUID",
  "requester_user_id": "UUID",
  "requester_session_id": "UUID",
  "admin_user_id": "UUID",
  "admin_role": "owner or admin",
  "parent_expires_at": "ISO8601 timestamp",
  "timezone": "valid enrolled Home IANA timezone",
  "items": [
    {
      "submission_id": "UUID",
      "occurrence_id": "UUID",
      "assignee_user_id": "UUID",
      "assignee_display_name": "nonblank display name, or Family member",
      "title": "nonblank occurrence title snapshot",
      "item_type": "task or chore",
      "submission_status": "pending",
      "assignment_status": "awaiting_approval",
      "points": 3,
      "submitted_at": "original ISO8601 timestamp",
      "requires_approval": true,
      "requires_photo": false,
      "evidence_status": "not_required"
    }
  ],
  "next_cursor": null
}
```

All keys above are required, including `next_cursor`, even when null. UUIDs are actual authoritative identifiers. Points are the nonnegative occurrence snapshot, not an instruction to credit a balance. Parent identity/role/expiry must come from the validator; requester identity/session and Home come from current server authority. The client verifies these echoes against its active scope and relocks on mismatch. A read does not extend PIN authority; the client uses the earlier of the existing confirmed deadline and the returned server deadline.

Order rows oldest first by **`(chore_submissions.submitted_at, chore_submissions.id)` ASC**. Apply a strict greater-than composite cursor. Select at most `requested_page_size + 1` eligible rows to determine whether more exist. If more exist, return only the requested number, and set:

```json
"next_cursor": {
  "submitted_at": "exact submitted_at of the LAST returned item",
  "submission_id": "UUID of that same item"
}
```

Otherwise return `next_cursor: null`. Do not emit a cursor without rows, repeat a cursor, use OFFSET, silently truncate a server overflow or convert timestamps through the device timezone. The client preserves the timestamp string for the next request and uses its parsed Date only for display in the returned household timezone. Concurrent queue changes are not a multi-page snapshot guarantee; refresh replaces the loaded queue, and review always revalidates selected authoritative submission IDs.

## Evidence version 1

For photo-free work return `requires_photo:false, evidence_status:not_required`. No evidence prompt, camera or upload is introduced.

For a photo-required pending submission, v1 returns `requires_photo:true, evidence_status:unavailable` and **no photo path, URL, signed URL, object metadata or token**. The iPad marks photo review unavailable and disables its decisions. Existing iPhone/personal photo review remains unchanged.

A later, separately reviewed evidence contract must verify same Home/submission, canonical existing storage reference, current ownership/existence/access, cleanup protections and the same valid parent session before returning an opaque authorized evidence handle or short-lived authenticated read. Do not expose arbitrary `photo_path`, fetch external URLs or broaden storage grants. Do not claim photo evidence was reviewed while this path is missing. No bucket or upload changes belong to this handoff.

## Existing review mutation — unchanged

`review_chore_submission_with_admin_session` remains:

- `requested_home_id`: current enrolled Home.
- `requested_session_token`: current server-issued parent token.
- `requested_submission_id`: exact selected queue submission.
- `requested_decision`: `approved` or `needs_redo`.
- `requested_admin_note`: explicit NULL for this UI.
- `requested_points_awarded`: explicit NULL; backend determines snapshot points.

Result remains the existing **UUID**. No new points, redo or completion function is proposed. Successful and uncertain outcomes reload the protected queue and restricted week reader. No automatic mutation replay or optimistic points/status award. The existing server engine must retain pending-state, membership, unique-review/credit and concurrency enforcement.

## Required backend tests before any installation approval

Use the iPhone package's isolated synthetic PostgreSQL harness and prepared actual-function bodies. Test missing/expired/revoked/wrong-Home/session parent tokens; completion-token substitution; ordinary/anonymous/member denial; removed requester/parent/authorizer, role changes and revocation races; cross-Home/child identity; current attempts and task/chore/unsupported mode boundaries; exact bounded oldest-first pagination across equal timestamps and microsecond precision; empty and oversized responses; protected evidence omission; no points/read side effects; and coexistence with the unchanged review/redo/points engine.

After separate review/approval, recheck actual target/source/ACL/hook/schema-cache, coordinated PIN V2/older-client transition and genuine restricted JWT/gateway behavior. No SQL or deployment permission is implied by this document. The iPad's new `readContractInstalled`, `queueReadsEnabled` and `reviewEnabled` remain false until the separately reviewed contract is implemented, deployed and verified.
