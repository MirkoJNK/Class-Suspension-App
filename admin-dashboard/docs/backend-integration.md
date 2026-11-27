# Backend integration

This is a frontend contract and handover guide, not a deployed API. Source models and validation are the implementation reference. The submitted SRS remains authoritative until changes are approved by the group.

## Data and authorization

Use stable organization, campus, announcement, revision and account IDs. Store school sector (`public`/`private`), canonical PSGC jurisdiction, offered levels and active campus state separately. The six level IDs are `preschool`, `elementary`, `jhs`, `shs`, `college`, `graduate`. School scope is an intersection of owning school, selected campus(es) and levels. LGU scope is an intersection of authorized municipality, sector(s) and levels. Missing metadata is not a wildcard. Preserve historical campus references; do not reassign archived IDs.

System administrators manage organizations and access; they do not publish as schools or LGUs. Organization account state (`active`/`suspended`) and verification are distinct: an active unverified organization cannot publish. Require active membership and verified active organization, enforce tenant and issuer permissions on every server read and write, and recheck on commit. Reactivation must not verify an organization or restore revoked members. LocalStorage, fixture identities and client-supplied official flags are not authorization.

## Announcement contract

| Dashboard type | Wire ID | Effective period | Arrangement for new writes |
|---|---|---|---|
| Class suspension | `class_suspension` | Full PHT day or inclusive date range | `full_suspension`, `online_asynchronous`, `online_synchronous` |
| Partial class suspension | `partial_suspension` | Exact positive date-time range | Absent/null |
| Resumption | `resumption` | Publication event; no effective bounds | Absent/null |
| Emergency | `emergency` | Existing emergency lifecycle | Absent/null |
| Weather advisory | `weather_advisory` | Informational | Absent/null |
| General notice | `general_notice` | Informational | Absent/null |

Philippine calendar dates use Asia/Manila; wire timestamp intervals are start-inclusive/end-exclusive. A full suspension from Nov 26–28 inclusive maps to `2026-11-25T16:00:00.000Z` through `2026-11-28T16:00:00.000Z`. If using date-only wire fields instead, both calendar endpoints are inclusive. Do not mix the two representations. Partial ranges permit any strictly positive duration, including overnight and multiple days. Type is explicit, not inferred from duration. Preserve legacy timed/arranged records and immutable revisions without silently widening or retyping them.

Representative fictional partial suspension payload (server-shaped, not a deployed endpoint):

```json
{
  "id": "example-partial",
  "title": "Partial class suspension",
  "message": "Classes are suspended during the stated period.",
  "issuer": "School example",
  "official": true,
  "announcementType": "partial_suspension",
  "arrangement": null,
  "lifecycle": "published",
  "issuerOrganizationId": "usc-preview",
  "issuerType": "school",
  "schoolIds": ["usc-preview"],
  "campusCoverage": "targeted",
  "campusIds": ["usc-talamban"],
  "levelIds": ["college"],
  "publishedAt": "2026-11-26T00:00:00.000Z",
  "effectiveStart": "2026-11-26T00:00:00.000Z",
  "effectiveEnd": "2026-11-26T12:00:00.000Z"
}
```

For LGU notices use `issuerType: "lgu"`, canonical `jurisdictionId`, explicit `schoolSectors`, and `levelIds` instead of school/campus audience selection. Use actual committed `publishedAt`, version and source identity. `publishAt` is intended publication, not proof of publication.

New resumption is a neutral event with local `modelVersion: 4`, `neutralResumption: true`, absent arrangement and no bounds. Proposed wire discriminator is `neutralResumption: true`; the adapter must expose actual committed event/revision time (`statusEventAt` locally) and the same canonical scope. A permitted event releases matching earlier active cancellation, not unrelated future-effective or later suspensions. The current mobile reference resolver still requires `face_to_face` for resumption fixtures; this gap must be fixed and tested before live integration. Never invent bounds or arrangements to conceal it. The trusted server must resolve live status.

## Lifecycle and actions

| Display status | Owned announcement actions |
|---|---|
| Active | View, Edit, Cancel |
| Scheduled | View, Edit, Cancel |
| Draft | View, Edit |
| Past | View, Duplicate |
| Cancelled | View |

A future-effective published record and an unpublished scheduled record both display Scheduled, but their actual lifecycles are different. A published resumption event displays Past. Preserve actual publication and effective fields. External LGU notices are read-only to schools; only matching published current/future-effective records appear in the school overview. Never inflate owned metrics or expose unpublished schedules.

On each publish, edit or cancel, recheck authorization, current lifecycle, original version, effective interval, audience and conflict evidence atomically. Existing local outcomes: `ALLOW`, `BLOCK_FULLY_COVERED`, `PARTIAL_CONFLICT`, `UNRESOLVED_POLICY`, `ACCESS_DENIED`. Retain historical records, deduplicate committed events and queue notification jobs separately. Implement a real scheduler that revalidates at execution; the local frontend has none. Recipient estimates are not delivery receipts.

The original SRS FR-3.3/BR-2 school precedence differs from the proposed local LGU suspension protection (including time-limited partial suspension). Obtain group approval before server implementation. Unresolved online/hybrid/government authority and emergency lifetime rules require explicit decisions. Weather data does not set class status. Use the approved 06:00 PHT reference fallback only after a trustworthy no-match resolution, not a network failure.

## Audit and backend responsibilities

FR-10.5 and PB-30: record actor, action, target, version and trusted server time in immutable audit storage. Announcement audit events also capture `announcementType` and `noticeVersion` at commit. Preserve previous event types after edits; unknown legacy types and non-announcement actions show a dash. Prevent unauthorized audit modification and cross-tenant reads. Current client timestamps and local writes are not secure server audit evidence.

Implement trusted authentication and membership verification, organization provisioning/invitations, school directory, publication/revisions/cancellation, official resolver, scoped feed, push queue/delivery, secure auditing and scheduling. No Firebase collection paths or production credentials are defined by this frontend. Coordinate with the mobile API boundary and the submitted SRS rather than treating the sample data as real.
