# dsaialap Design System

Single source of truth for the calm, trustworthy, WhatsApp Business-capable mobile app and Stripe/Twilio-grade `/developers` portal. Uses dsaialap's own identity (**Nilkantha** deep kingfisher teal `#0F6D5E` / `#2FC9A8`) — no copied logos, names, colors, or icon packs.

## 1. Color Tokens

Implementation: `mobile/lib/core/theme/dsaialap_theme_ext.dart` (`DsaialapThemeExt`).
Web portal implementation: shared CSS custom properties in `frontend/tokens.css` (`:root` dark default, `html[data-theme="light"]` light), linked by `frontend/developers.html`.

- **1 brand accent**: `primaryAccent` (deep kingfisher teal).
- **Neutral surface scale**: `canvas` → `surface` → `surfaceRaised`.
- **Semantic states**: `success`, `warn`, `danger`, `info`.
- **Fixed transport colors**: `mesh` (offline ~200m), `voip` (Internet/WebRTC), `gsm` (native SIM).
- **Contrast contract**: Text tokens `>= 4.5:1` against `canvas`, `surface`, and `surfaceRaised`. Non-text UI border (`borderStrong`) `>= 3.0:1` against all three surfaces.

| Token | Light | Dark | Role |
| --- | --- | --- | --- |
| `canvas` | `#F3F6F5` | `#0B1412` | App background |
| `surface` | `#FFFFFF` | `#111E1B` | Cards, sheets, nav bar |
| `surfaceRaised` | `#E6ECEA` | `#182A26` | Skeletons, pressed tiles, snackbars |
| `primaryAccent` | `#0F6D5E` | `#2FC9A8` | Primary interactive accent |
| `onPrimaryAccent` | `#FFFFFF` | `#06201B` | Text/icons on primary accent |
| `textPrimary` | `#0D1F1B` | `#EAF6F2` | Headings & primary copy |
| `textSecondary` | `#3F5952` | `#9CB8B0` | Captions, metadata, hints |
| `borderStrong` | `#637A74` | `#5C7870` | Non-text focus/input borders (`>= 3:1`) |
| `bubbleMine` | `#D7EFE9` | `#123C33` | Outgoing chat bubble surface |
| `bubbleOther` | `#FFFFFF` | `#111E1B` | Incoming chat bubble surface |
| `success` / `onSuccess` | `#166534` / `#FFFFFF` | `#4ADE80` / `#06201B` | Connected, delivered, read, accept |
| `warn` | `#92400E` | `#FBBF24` | Pending, reconnecting, fair quality |
| `danger` / `onDanger` | `#B91C1C` / `#FFFFFF` | `#F87171` / `#0B1412` | Errors, missed call, end call |
| `info` | `#1D4ED8` | `#60A5FA` | Informational notices, links |
| `mesh` | `#0F766E` | `#3DE0C2` | Offline ~200m mesh transport |
| `voip` | `#6D28D9` | `#A78BFA` | Internet / WebRTC transport |
| `gsm` / `onGsm` | `#9A3412` / `#FFFFFF` | `#FBBF24` / `#0B1412` | SIM / GSM fallback transport |

Exact WCAG ratios are verified automatically by:
- `node scripts/verify-design-tokens.mjs` (runs in Node & CI)
- `mobile/test/design_system_test.dart` (runs in Flutter CI)

## 2. Spacing Scale

Only these 6 values are permitted:

| Token | Value | Use |
| --- | --- | --- |
| `spaceXs` | `4 dp` | Micro gap between icon & label |
| `spaceSm` | `8 dp` | List gaps, chip spacing |
| `space12` | `12 dp` | Compact padding, avatar-to-text gap |
| `spaceMd` | `16 dp` | Standard screen & card padding |
| `spaceLg` | `24 dp` | Section separation, empty-state padding |
| `spaceXl` | `32 dp` | Hero / call header breathing room |

## 3. Radii Scale

Only these 4 values are permitted:

| Token | Value | Use |
| --- | --- | --- |
| `radiusSm` | `8 dp` | Skeleton bars, compact badges |
| `radiusMd` | `12 dp` | Inputs, snackbars, transport strip |
| `radiusLg` | `16 dp` | Cards, chat bubbles, bottom sheets |
| `radiusFull` | `999 dp` | Pills, unread badges, call control buttons |

## 4. Typography (Max 5 Styles)

Fallback chain for Bangla (`bn`): `['Noto Sans Bengali', 'Hind Siliguri', 'Kalpurush', 'sans-serif']`.
All layouts must scale up to `1.5x` text scale without horizontal or vertical overflow (`Expanded`, `Flexible`, `Wrap`, scrollable sheets).

| Style | Size / Line-Height | Weight | Helper |
| --- | --- | --- | --- |
| Display | `28 / 1.2` | `800` | `tokens.displayStyle` |
| Title | `18 / 1.3` | `700` | `tokens.titleStyle` |
| Body | `15 / 1.45` | `400` | `tokens.bodyStyle` |
| Label | `13 / 1.3` | `600` | `tokens.labelStyle` |
| Caption | `12 / 1.35` | `500` | `tokens.captionStyle` |

On the web portal (`/developers`), headings/UI use `Plus Jakarta Sans` and code/metrics use `IBM Plex Mono` with `font-variant-numeric: tabular-nums`.

## 5. Motion & Reduce-Motion

- Duration budget: `150 ms` (`motionFast`), `200 ms` (`motionNormal`), `250 ms` (`motionSlow`).
- Single shared curve: `Curves.easeOutCubic` (`DsaialapThemeExt.motionCurve`).
- Reduce-motion: call `DsaialapThemeExt.motionDuration(context, ...)` (returns `Duration.zero` when `MediaQuery.disableAnimations` is true). Looping skeletons stay static when animations are disabled.
- Web portal honors `@media (prefers-reduced-motion: reduce)`.

## 6. Component Inventory

Implemented in `mobile/lib/core/widgets/ux_primitives.dart`:

- `AppButton` (primary / secondary, `>= 48dp` target)
- `AppInput` (search/form wrapper with `borderStrong` focus ring & semantic label)
- `ChatBubble` (mine/other, transport tag, timestamp, delivery ticks, pending reason)
- `ChatListTile` (avatar, pinned indicator, label tags, typing state, unread badge, delivery tick)
- `UnreadBadge` (`99+` cap, high-contrast accent surface)
- `StatusPill` (semantic tone + explicit icon + text, never hue-only)
- `CallControlButton` (`>= 60dp` circular target, explicit label + `Semantics`)
- `CallQualityIndicator` (3-bar signal strength paired with text label)
- `AppBottomSheet` (consistent `radiusLg` top sheet with handle)
- `showAppSnackBar` (floating, calm, `borderStrong` outline)
- `SkeletonListTile` (matches list tile geometry, reduce-motion safe)
- `EmptyStateCard` (icon, title, body, optional single primary action)
- `ErrorStateCard` (danger icon, plain-language reason, retry button)
- `OfflineBanner` (calm warn/info banner for server wake or offline queue)
- `PermissionDeniedCard` (explains required permission + fallback route)

## 7. Anti-Hardcode Rule

Feature code under `mobile/lib/features/` **must not** contain raw `Color(0x...)` literals or legacy `AppTokens.*` references. All colors, spacing, radii, and typography come from `DsaialapThemeExt.of(context)`. This is enforced by both `scripts/verify-design-tokens.mjs` and `mobile/test/design_system_test.dart`.

## 8. Screen State Contract

Every mobile screen defines localized (`en` / `bn`) handling for:
1. **Loading** — `SkeletonListTile` placeholders
2. **Empty** — `EmptyStateCard` with icon + one action
3. **Error** — `ErrorStateCard` with retry action
4. **Offline** — `OfflineBanner` explaining queued local-first behavior
5. **Permission denied** — `PermissionDeniedCard` with honest fallback path
