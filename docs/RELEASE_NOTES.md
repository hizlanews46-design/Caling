# Release Notes — dsaialap Mobile `1.0.0+1` (Draft)

## Highlights
- **SDK & CI Stability:** Raised Dart SDK constraint in `mobile/pubspec.yaml` to `>=3.6.0 <4.0.0` (enabling digit separators and `Color.withValues(alpha: ...)`), added `mobile/analysis_options.yaml` without global warning suppressions, and pinned GitHub Actions CI to Flutter `3.27.4` (`stable`).
- **PR Preview & Coverage:** Updated `.github/workflows/build-apk.yml` to run `flutter test --coverage --concurrency=1`, upload `lcov.info`, upload PR debug APK preview artifacts, and post a summary comment on pull requests.
- **Testable Platform Boundaries:** Extracted pure `AdaptiveMediaPolicy` + `VideoMediaControl` and injectable `MediaPermissionChecker` in `WebRtcCallService`, and introduced `MeshService` behind `MeshCubit`.
- **Accessibility Improvements:** Expanded mesh radar peer blips to a `48x48dp` minimum touch target with screen-reader `Semantics` labels, and replaced hardcoded button foreground colors in the incoming-call sheet with semantic `tokens.onDanger` and `tokens.onSuccess`.
- **Expanded Test Coverage:** Added unit tests for `AdaptiveMediaPolicy`/`WebRtcCallService`, `MeshCubit`, and `SettingsCubit`; expanded accessibility checks to `2.0x` text scale with Material tap-target, label, and contrast guidelines; expanded responsive/golden matrix (`360dp`, `430dp`, `800dp`, `en`/`bn`, light/dark); and added `integration_test/app_flow_test.dart`.

## Known Limitations & Follow-Ups
- `mobile/pubspec.lock` must be generated with Flutter `3.27.4` and committed before reproducible release builds.
- Baseline golden PNGs under `mobile/test/goldens/` must be generated and reviewed in CI/local Flutter environment.
- Legacy `DsaialapTokens` screens (`MOBILE-THEME-01`), deprecated `InCallScreen` caller (`MOBILE-LINT-01`), and `AppStrings` Bengali-only shim (`MOBILE-L10N-01`) remain tracked for follow-up.
- Real-device WebRTC, live TURN capacity, dual-SIM fallback, profile-mode frame timing, and store review remain pending verification.
