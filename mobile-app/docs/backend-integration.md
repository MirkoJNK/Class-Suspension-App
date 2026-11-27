# Mobile backend integration

These are existing frontend boundaries and proposed integration requirements. No real server is included. Source validation and the submitted SRS remain the implementation and requirements references.

## Existing API configuration

Set the trusted HTTPS base URL using `--dart-define=READY_TO_GO_API_BASE_URL=https://your-api.example`. The HTTP repositories in `lib/src/data/` use these paths:

- `GET /v1/schools` — a JSON object containing `schools`; see `School.fromJson` and `Campus.fromJson` in `domain/school.dart` for exact fields and validation.
- `GET /v1/student/status?schoolId=...&campusId=...&levelId=...` — authoritative `HomeStatus` object; requires `official: true`, `resolverApproved: true`, matching school/campus/level identity, issuer and timezone-aware `checkedAt`/`updatedAt`. State is `ongoing`, `suspended`, `partial` or `waiting`. Missing/failed/untrusted data is unavailable, not proof of ongoing classes. Scope, effective period and controlling announcement ID are required where applicable by the model.
- `GET /v1/student/announcements?schoolId=...&campusId=...&levelId=...` — object with `officialScopeResolved: true` and `items`, parsed by `HomeNotice.fromJson`. Each item must have trusted issuer provenance, stable ID, title, message, publication time and appropriate targeting. The app additionally checks scope via `appliesTo`.
- `GET /v1/student/weather?schoolId=...&campusId=...&levelId=...` — existing `HomeHttpDataSource` weather contract, with validated city and timestamps. The campus weather implementation also uses `OpenMeteoWeatherRepository`; preserve the current repository/controller boundary rather than treating weather measurements as announcements.

Use `lib/src/domain/home_models.dart`, `lib/src/domain/school.dart`, `lib/src/data/home_data_source.dart` and `status_repository.dart` for the exact JSON field contracts. Do not use fake official flags or trust an arbitrary client-provided identity. The backend owns official resolver and scope decisions. `RTG_WEATHER_PREVIEW=false` disables the debug weather fixtures; preview sources are intended for debug builds only.

## Shared announcement semantics

Wire IDs: `class_suspension`, `partial_suspension`, `resumption`, `emergency`, `weather_advisory`, `general_notice`. Education IDs: `preschool`, `elementary`, `jhs`, `shs`, `college`, `graduate`. Match by canonical organization/campus/level and LGU jurisdiction/sector, not displayed names. Retain stable IDs, source versions and history. Keep cache isolated by complete follow identity.

New full suspensions can span consecutive full PHT days. Date-only input end is inclusive; exact timestamps are half-open [start, end). Do not mix date-only and exact fields. Partial suspension has arbitrary positive exact range and null arrangement. Class suspension arrangements are distinct from audience mode and include `full_suspension`, `online_asynchronous`, `online_synchronous`. Legacy records must remain readable. Weather advisory and general notices cannot independently set class status.

**Known compatibility gap:** the current dashboard emits arrangement-free publication-triggered resumption events (neutral discriminator in the proposed adapter, no effective bounds). The mobile preview reference evaluator and fixture builder still use `ClassArrangement.faceToFace`/`face_to_face` for release behavior. The parser accepts null arrangements, but this does not prove event behavior. A follow-up must update the preview/reference semantics and test Feed/Details/status with the new contract. Do not create fake effective bounds or hidden arrangements. The live status must remain server-authoritative.

The original SRS school precedence and proposed LGU priority differ. Obtain a group-approved policy before implementing the trusted server resolver. Resolve online/hybrid, government conflicts and emergency lifetime rules explicitly. Use cutoff fallback only after a trustworthy no-match result, not on transport failure.

## Integration points

- `services/auth_repository.dart`: implement `StudentAuthRepository` with real authenticated identities, account creation, password reset, Google sign-in and session restoration. The existing fallback deliberately does not simulate successful accounts.
- `data/school_directory.dart`, `data/home_data_source.dart`, `data/status_repository.dart`: trusted directory, scoped notices and status. Server authorization and secure transport are required.
- `data/profile_store.dart`, `data/settings_store.dart`: local profile and settings storage; coordinate user-specific synchronization and migrations without breaking composite follow identity.
- `services/notification_permission_service.dart`, `services/reminder_scheduling_service.dart`: permission/preference boundaries. Real push registration, scheduled reminders, routing, targeting, deduplicated delivery and receipt handling remain integration work.
- `data/compact_preview.dart`, `data/home_preview_data.dart`, `features/developer/`: debug inputs and reference behavior, never production authority.

No server collections, credentials, real accounts or live notification delivery are provided here. Real backend integration and Flutter runtime verification remain pending.
