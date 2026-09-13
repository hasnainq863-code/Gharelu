# Servly Phase 2 duplicate and dead-code candidate report

Audit date: 2026-08-22 (Asia/Karachi)  
Decision: no source deletion or consolidation performed

The required reference, import, route, test, security-contract, and string-reference searches found the candidates below. Each has only self-definition references in the searched current source, but repository history and the very large pre-existing uncommitted worktree make deletion less safe than retention. None was removed merely to reduce line count.

| Candidate | Evidence | Why retained |
| --- | --- | --- |
| `lib/features/auth/presentation/screens/auth_screen.dart` / `AuthScreen` | Not imported by the current router and no current call/reference outside its file. | It is a complete phone-entry composition and may be intentional design scaffolding; deleting its user-visible copy without owner confirmation would violate copy-preservation policy. |
| `lib/features/tracking/presentation/screens/worker_tracking_test_screen.dart` / `WorkerTrackingTestScreen` | No current route/import/test reference outside its file. | It is an explicit diagnostic harness for the live tracking controller; operational tooling may be invoked manually. |
| `lib/shared/widgets/common/servly_state_panel.dart` / `ServlyStatePanel` | Only self-definition references. | It is a reusable design-system primitive and could be planned for current UI migration work. |
| `lib/shared/widgets/surfaces/servly_bottom_action_bar.dart` / `ServlyBottomActionBar` | Only self-definition references. | It is a reusable surface primitive; lack of current consumers does not prove obsolescence. |
| `lib/shared/widgets/inputs/password_field.dart` and `lib/features/auth/presentation/widgets/password_field.dart` | Both declare `PasswordField`; neither has a current external textual reference. Implementations are not behavior-equivalent: one is a minimal `TextField`, the other a validated stateful `TextFormField` with visibility and autofill behavior. | Consolidation could silently change auth validation, autofill, copy, or design behavior. Owner/history confirmation is required first. |

Search scope included `lib`, `test`, `security-tests`, Firestore proposal rules, and Supabase source while excluding backup/vendor/generated content. No reflection framework or generated route registry was found for these classes, but IDE reference absence alone was not treated as deletion proof.

## Deleted or consolidated items

None.

## Recommended future cleanup procedure

For each candidate, confirm ownership and intended roadmap, check version-control history, run a full build/reference graph, remove only one logical item, then immediately run formatter, analyzer, full Flutter tests, static contracts, and relevant emulator suites. Preserve a snapshot before deletion.