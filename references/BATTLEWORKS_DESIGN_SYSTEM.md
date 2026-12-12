# BattleWorks Design System v1.0

Status: Proposed normative standard, pending native Studio gallery approval.
Merge into `docs/ui/FRAMEWORK.md`; do not maintain a competing permanent specification. Existing screen specs govern functionality; this standard governs presentation and interaction. `AGENTS.md` requires reading the framework before UI work.

## 1. Architecture and ownership

Reuse `src/client/UI/InteractionStyle.luau` for typography, spacing, control geometry and interaction styling, and `src/client/UI/Theme.luau` for named palettes and shell identity. Inspect existing APIs before extending them. Each token has one code owner; documentation mirrors the approved values. Shared factories/components consume semantic tokens, never screen-local copies. Do not build a parallel framework. Screen-specific artwork, tank paint, world markers and data visualizations are not generic control styling. Document exceptions and their rationale.

## 2. Typography

Use Gotham for proportional UI text and Roboto Mono for code, console and technical telemetry only. Verify supported Roblox FontFace families and weights in Studio; if unavailable, choose one supported equivalent centrally and document it. Do not mix proportional families. Base sizes are Roblox UI offset units, not physical pixels.

| Token | Family | Weight | Size |
|---|---|---|---:|
| Heading1 | Gotham | Bold | 26 |
| Heading2 | Gotham | Bold | 20 |
| Heading3 | Gotham | Medium | 16 |
| WindowTitle | Gotham | Bold | 20 |
| TabLabel | Gotham | Medium | 16 |
| ButtonLabel | Gotham | Medium | 14 |
| Body | Gotham | Regular | 14 |
| FieldLabel | Gotham | Medium | 14 |
| Caption | Gotham | Regular | 12 |
| FinePrint | Gotham | Regular | 11 |
| Code | Roboto Mono | Regular | 14 |
| Telemetry | Roboto Mono | Regular | 12 |

Examples: H1 = Motor Pool; H2 = Installed Equipment; H3 = Device Configuration; Body = Select a program to load; Caption = 4 scanners mounted. FinePrint is nonessential metadata only. Never shrink critical labels to fit. Wrap or reflow instead. Use left alignment for prose and form labels, right alignment for comparable numeric columns, and centered button labels. Avoid unrestricted TextScaled; use centralized responsive rules.

## 3. Named palettes

Use Engineering for configuration and technical tools; Military for Motor Pool and military-themed shell surfaces. Preserve existing chain/dog-tag artwork and screen-specific identity. Both themes use identical component geometry and interaction behavior. Theme selection is explicit at the surface root, inherited by children.

| Semantic token | Engineering | Military |
|---|---|---|
| Window | #0C1726 | #1C241B |
| Panel | #132438 | #283325 |
| Card | #1B3047 | #35432E |
| Input | #091320 | #151D14 |
| Border | #34516D | #687458 |
| Hover | #28445F | #46573C |
| TextPrimary | #F1F5F9 | #F1F5E8 |
| TextSecondary | #A8BDD1 | #B9C1A5 |
| TextMuted | #8298AE | #9BA68A |
| PrimaryAction | #F59E0B | #C9A45C |
| OnPrimary | #111827 | #111827 |
| Selection | #1677D2 | #62794B |
| OnSelection | #FFFFFF | #FFFFFF |
| DisabledSurface | #263546 | #343C30 |
| DisabledText | #8298AE | #9BA68A |
| Focus | #93C5FD | #E5C984 |

Shared semantic colors: Information #60A5FA; Success #4ADE80; Warning #FACC15; Danger #DC2626; PositiveAction #15803D; OnDanger/OnPositive #FFFFFF. Modal backdrop #080F19 at 65% opacity. Status colors must also have text or icon cues. Device colors: Drivetrain #E56565; Turret #60A5FA; Weapon #FFA94D; Scanners #7BC96F. Preserve device associations across hardware, bus and related charts; do not use device color alone to indicate status.

Validate actual foreground/background contrast in both themes: target at least 4.5:1 for normal enabled text, 3:1 for large text and meaningful control boundaries. Adjust centrally if necessary, record changes before approval. Do not assume every proposed color pairing passes.

## 4. Geometry and spacing

Spacing scale: 4, 8, 12, 16, 24, 32. Window padding 16; section gap 24; card padding 12; card gap 8; label-to-field gap 4; form row gap 12; button gap 8. Window radius 10; card radius 8; control radius 6; border 1; scrollbar width 6. Standard control height 36; compact desktop 28; large 44. Minimum effective touch target 44 x 44; increase layout spacing rather than overlap targets. Input/dropdown height 36; checkbox visual size 18 with larger hit area. Icons 16 or 20. Use shared image assets, not arbitrary Unicode glyphs. No arbitrary geometry overrides for standard components.

## 5. Button catalog

| Variant | Fill | Text | Examples |
|---|---|---|---|
| Primary | PrimaryAction | OnPrimary | Save, Apply, Continue |
| Secondary | Card, Border stroke | TextPrimary | Cancel, Back, Close |
| Selection | Selection | OnSelection | Active tab, selected item |
| Positive | PositiveAction | OnPositive | Run, Start |
| Destructive | Danger | OnDanger | Delete, Discard |
| Icon | Card, Border stroke | TextPrimary | Plus, Minus, Undo, Redo, Close |
| Disabled state | DisabledSurface | DisabledText | Unavailable action |

Stop is a dedicated execution action using the danger treatment, but is not automatically a destructive data operation and need not prompt for confirmation. Standard button label 14 medium, horizontal padding 16, height 36, radius 6. Icon button has accessible name and tooltip where appropriate. Use intrinsic label width plus padding; avoid oversized stretched buttons except intentional full-width layouts. One primary action per action group. Place primary action at trailing edge, secondary actions before it. Wrap or stack on compact screens without changing semantics.

States: normal = role tokens; hover = centrally blend fill 10% toward white; pressed = blend 12% toward black; focus = 2-unit Focus outline, visible independently of hover; disabled = disabled tokens and no activation. Selected is persistent, not hover. Validate contrast in all states and tune centrally. Touch must not depend on hover; controller focus must be visible.

## 6. Window catalog

### A. Workspace

For Configure Tank, Motor Pool, editor tools and complex configuration. Title bar 44, optional tab bar 40, content padding 16, optional footer 56. Window background, 1-unit border, radius 10. Title left, optional contextual metadata, one close control right. Drag via title bar where appropriate, clamp to usable viewport. Keep shell dimensions and position stable when changing tabs. Content owns scrolling; header and footer stay accessible. Hide footer when no actions/status are needed; do not leave an empty bordered bar. Tabs use TabLabel, selection token and consistent padding; compact layouts scroll or reflow navigation. No duplicate window headers inside tab content. Size constraints must derive from usable content, not arbitrary minimums.

### B. Modal

For confirmations, warnings, errors and short selections. Centered, suggested desktop width 420, constrained to safe viewport with content scrolling if needed. Same typography, border, radius and controls as workspace. Title bar 44; body padding 16; action area minimum 56, grows for wrapped actions. Dim backdrop, block underlying input, trap focus and restore focus on dismissal. Escape/Back maps to safe cancel where permitted. Do not stack unrelated modals. Example: Unsaved Changes / You have unapplied changes to this tank. / Cancel | Discard | Apply & Close. Cancel preserves draft; discard explicitly restores prior state; apply closes only on successful validation and persistence.

Full-screen routes and HUDs share tokens and controls but do not need a window shell. Preserve screen-specific navigation rules in APPLICATION_SHELL.md.

## 7. Shared components and examples

Use or consolidate production components for text, buttons, icon buttons, workspace, modal, tabs, cards, form fields, dropdowns, sliders, checkboxes, scroll panels, status indicators, notifications and tooltips. Names are conceptual, not required new modules.

- Equipment card: left-aligned category/icon, equipment name below or alongside; padding 12, gap 4, radius 8. Avoid giant empty cards and unsupported glyphs.
- Programs: library list with meaningful empty state, selected item indicator, compatibility filter and existing save/open actions. No duplicated source editor.
- BW Code: proportional labels and navigation, mono source/console; preserve working draft and execution state. Compact source/console switching must retain both.
- Bus: preserve segmented allocation and device colors; stack columns when narrow; sliders and numeric values remain accessible.
- Form field: label above control, optional helper below; validation message near field; no placeholder-only label.
- Scroll panel: consistent scrollbar, no hidden inaccessible controls; avoid nested scrolling where practical.
- Status: concise label plus icon/color; notifications must not obscure critical controls.

## 8. Navigation and responsive behavior

Back returns to previous route; Close dismisses; Cancel abandons the current operation without committing; Save persists; Apply commits configuration. Preserve existing semantics and document exceptions. Protect unsaved changes on every relevant dismissal path, including keyboard/controller shortcuts. Prevent manual gameplay input leaking through focused configuration UI; preserve autonomous BW execution behavior unless explicitly specified otherwise.

Test desktop 1920x1080 and 1280x720, compact landscape 844x390 and portrait 390x844 where supported. Respect Roblox safe areas and reserved controls. Use available space, not device name, to choose layout. Never clip essential controls, overlap touch targets, or reduce critical text below approved size. For unsupported orientations provide an explicit usable fallback. Verify keyboard, mouse, touch and controller navigation. Maintain focus and draft state on tab switches.

## 9. Production component gallery and approval

Create a developer-only Studio gallery using the actual production factories, not separately styled examples. Provide a theme switch and desktop/compact previews. Show all typography tokens with labels and sizes; all palette swatches with token names and hex values; every button variant and state; icons; inputs; dropdowns; sliders; checkboxes; cards; tabs; status/notifications; scroll panels; both window shells; a draft-confirmation example; focus and touch targets. Include representative Programs, Hardware and Bus content without adding gameplay features. Ensure gallery cannot be accessed by production players.

## 10. Compliance and delivery gates

Add practical automated checks for direct font/size/color/standard geometry assignments outside approved framework modules, with explicit allowlists for artwork, gameplay colors, data visualization and documented exceptions. Baseline existing violations and prevent new ones; do not block the whole repository on legacy debt. Test component states, layout constraints, draft protection, focus, navigation and existing gameplay regressions. Automated tests do not establish native visual correctness.

Implementation order: (1) reconcile standards with existing framework; (2) implement tokens and shared controls; (3) build gallery and Studio review build; (4) obtain explicit visual approval; (5) migrate Configure Tank as pilot and verify; (6) resume prioritized Phase 3/4 migration in batches. No broader migration before approval. Preserve gameplay, interpreter, persistence, permissions and configuration restrictions. Report actual Studio checks separately from source inspection and automated tests. Record deviations and unresolved issues in existing documentation, not redundant new specs.
