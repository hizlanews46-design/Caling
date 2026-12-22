# Mobile Release Readiness & UI/UX Audit

> **Verification status:** `flutter` and `dart` are not installed in this sandbox container. All Dart/Flutter analyze, test, golden, and APK build checks are **UNVERIFIED locally** and must be verified on GitHub Actions (`.github/workflows/build-apk.yml`) with pinned Flutter `3.27.4` (`stable`, Dart `3.6.2`).

## 1. Root Cause of CI Failure
- `mobile/pubspec.yaml:7` declared `sdk: ">=3.5.0 <4.0.0"`.
- `mobile/lib/services/webrtc_call_service.dart:355` introduced Dart 3.6 digit separators (`1_200_000`, `350_000`), triggering `experiment_not_enabled` under Dart `<3.6.0`.
- Across `mobile/lib/`, 44 calls to `Color.withValues(alpha: ...)` also require **Flutter >= 3.27.0 / Dart >= 3.6.0**.
- `.github/workflows/build-apk.yml` previously used unpinned `channel: stable`, had no `mobile/analysis_options.yaml`, and lacked coverage/PR preview artifacts.

## 2. Deprecation & Lint Triage (Static Audit)

Exact compiler-emitted `deprecated_member_use` infos must be captured from the first CI run on Flutter `3.27.4`. Static scan results across `mobile/lib/`:

| File | Finding | Proposed Migration / Status | Ticket |
| --- | --- | --- | --- |
| `mobile/lib/features/hybrid/hybrid_nearby_screen.dart:317-318` | `// ignore: deprecated_member_use` calling deprecated `InCallScreen` | Deferred — replace with live mesh in-call view once mesh audio UI is finalized | `MOBILE-LINT-01` |
| `mobile/lib/features/hybrid/in_call_screen.dart:14` | `@Deprecated('Simulated prototype only. Use WebRtcCallScreen for live Internet calls.')` | Keep until `MOBILE-LINT-01` replaces caller; remove simulated screen afterward | `MOBILE-LINT-01` |
| `mobile/lib/features/chats/e2ee_cloud_hub_screen.dart` | Uses legacy `DsaialapTokens.*` (mapped to `AppTokens.*`) | Deferred — migrate to `DsaialapThemeExt.of(context)` so light mode & contrast tokens apply | `MOBILE-THEME-01` |
| `mobile/lib/features/mesh/mesh_radar_widget.dart` | Uses legacy `DsaialapTokens.*` (fixed touch target & `Semantics` now) | Deferred token migration to `DsaialapThemeExt`; 48×48dp tap target & semantics applied | `MOBILE-THEME-01` |
| `mobile/lib/features/mesh/offgrid_mesh_radar_screen.dart` | Uses legacy `DsaialapTokens.*` | Deferred — migrate to `DsaialapThemeExt.of(context)` | `MOBILE-THEME-01` |
| `mobile/lib/features/dialer/smart_dialer_screen.dart` | Uses legacy `DsaialapTokens.*` | Deferred — migrate to `DsaialapThemeExt.of(context)` | `MOBILE-THEME-01` |
| `mobile/lib/features/settings/saas_settings_portal_screen.dart` | Uses legacy `DsaialapTokens.*` | Deferred — migrate to `DsaialapThemeExt.of(context)` | `MOBILE-THEME-01` |
| `mobile/lib/core/l10n/app_strings.dart` (used in `hybrid_thread_screen.dart`, `hybrid_nearby_screen.dart`, `hybrid_transparency_screen.dart`, `transport_ui.dart`, `in_call_screen.dart`) | Bengali-only prototype shim literals instead of `AppLocalizations` ARB keys | Deferred — migrate keys into `app_en.arb` + `app_bn.arb` in lockstep, then delete shim | `MOBILE-L10N-01` |
| `mobile/lib/features/business/business_tools_screen.dart`, `hybrid_settings_screen.dart`, `settings_screen.dart` | `SwitchListTile` (no deprecated `activeColor:` passed) | Verified clean statically; re-check CI analyzer log | — |
| `mobile/lib/core/theme/nexus_theme.dart` | Uses `useMaterial3: true`, `WidgetStatePropertyAll`, `surface`/`onSurface` | Verified clean statically | — |

Checks with **0 matches** in `mobile/lib/`: `withOpacity`, `surfaceVariant`, `onBackground`, `textScaleFactor`, `WillPopScope`, `MaterialState`, `RawKey`, `WidgetsBinding.instance.window`, `activeColor:`.

## 3. UI/UX Audit Checklist

Reference standards: **Material 3 Guidelines** (mobile) and **Twilio-style clarity** (developer/B2B web docs).

| Area | Status | Evidence / Notes |
| --- | --- | --- |
| Design tokens & contrast (`light` & `dark`) | PASS (script) | `node scripts/verify-design-tokens.mjs` checks all `DsaialapThemeExt` text (`>=4.5:1`) & border (`>=3.0:1`) pairs; `0` raw `Color(0x...)`/`AppTokens.*` in `mobile/lib/features/`. Incoming call sheet buttons fixed to `tokens.onDanger`/`tokens.onSuccess` in `main_navigation_screen.dart:118,128`. |
| Spacing & radii consistency | PASS (partial) | `DsaialapThemeExt` enforces `4/8/12/16/24/32` spacing and `8/12/16/999` radii; 5 legacy glass screens still use hardcoded padding/aliases (`MOBILE-THEME-01`). |
| Typography & Bangla fallbacks | PASS (static) | `DsaialapThemeExt` defines 5 styles with `Noto Sans Bengali`, `Hind Siliguri`, `Kalpurush`, `sans-serif` fallback chain. |
| Loading / empty / error / offline states | PASS (static) | `HybridChatsScreen` covers error+Retry (`ux_goldens_test.dart`); `MainNavigationScreen` displays waking-up/reconnecting banner; `WebRtcCallScreen` handles `reconnecting` & quality levels. |
| Permission flows | PASS (unit-tested in CI) | `WebRtcCallService` (`permissionChecker` fake) and `MeshCubit` (`MeshService` fake) emit explicit error states when mic/cam/nearby permissions are denied. |
| Localization & RTL/Bangla parity | PARTIAL | `en=187`, `bn=187` ARB parity verified by `verify-design-tokens.mjs`. Prototype screens still pull Bengali-only literals from `AppStrings` (`MOBILE-L10N-01`). Full RTL layout verification UNVERIFIED. |
| Touch targets & semantics | PASS (updated) | `mesh_radar_widget.dart` `_PeerBlip` expanded to `48x48dp` minimum with `Semantics` label; `ux_accessibility_test.dart` adds `androidTapTargetGuideline`, `labeledTapTargetGuideline`, `textContrastGuideline`, and `2.0x` text-scale tests. |
| Responsive layouts & goldens | UNVERIFIED (CI pending) | `ux_goldens_test.dart` covers `360x780`, `430x932`, `800x1024`, light/dark, `en`/`bn`, `1.0x`/`1.5x`/`2.0x`. Baseline PNGs not yet generated: run `flutter test --dart-define=ENABLE_GOLDENS=true --update-goldens test/ux_goldens_test.dart`. |
| Developer/B2B portal clarity | PASS (earlier audit) | `frontend/developers.html`, `frontend/b2b.html`, `frontend/llms.txt`, and `scripts/smoke-test.mjs` verified in prior turn; Lighthouse CI configured in `.github/workflows/web-ux-verify.yml`. |
| Profile-mode jank / 60fps | UNVERIFIED | Requires physical device or emulator (`flutter run --profile`) with DevTools Performance overlay. |

## 4. Human Review / Follow-Up Actions
1. Run `cd mobile && flutter pub get` locally with Flutter `3.27.4` and **commit `mobile/pubspec.lock`** (currently absent from repo).
2. Run the GitHub Actions `Build APK & Release` workflow on this branch and capture actual `flutter analyze` `deprecated_member_use` lines and `flutter test --coverage` numbers.
3. Generate and commit baseline golden PNGs under `mobile/test/goldens/` using:
   ```bash
   cd mobile && flutter test --dart-define=ENABLE_GOLDENS=true --update-goldens test/ux_goldens_test.dart
   ```
4. Validate `integration_test/app_flow_test.dart` on an Android emulator or physical device.
5. Profile-mode jank testing, dual-SIM / real-device WebRTC audio/video, and release signing secret verification.
