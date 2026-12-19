# BattleWorks UI framework

In Battle Royale, the BattleWorks Home page opens automatically in Studio and
in the published client. In other modes, Studio still provides **Open UI Demo**
with a **Close** button for previewing the shell. Home opens a dossier with Personnel and Debrief tabs. The Debrief
shows sample data. Its links and the Personnel actions open the demo routes.
In Battle Royale, Training Grounds opens the live Playground through the
existing session. The dog tags stack into the Menu box below the Roblox controls. Click the
box to drop them back down or park them again.

In Studio, Home shows **Tank classes** after the server grants the existing Arena developer permission. F8 uses that same Home scope. The gallery uses private viewport cameras and tears down its panel and input connections when it closes or the route exits.

Home reads optional artwork from `home/paper.png`, `home/bunny-tank.png`,
and `home/river-crossing.png` through `UIAssets`. It uses a generated paper
finish and in-engine previews until those images are registered.

The header uses `branding/logo3.png` when it is registered in `UIAssets` and
shows the BattleWorks text title until then.

The default theme picks complete dog tag images from `dogtags/`.
A menu uses each variant at most once until it has used the entire pool.
Artwork stays fixed through resizing and selection. All tags share a responsive
height and preserve their selected image’s aspect ratio. The engraved label
uses dark text with a subtle highlight below it. Tags grow by 4% on hover and 9% when selected. Their connectors follow
the eyelets as the tags scale.

The olive panel discovers its artwork in `footlockers/olive/panels`.
Components display a solid color when their artwork is unavailable.
To register the source PNGs, configure
the Open Cloud credentials, then run the import and sync the generated modules.
[UI image import and configuration](ASSETS.md)

```sh
node tools/import-ui.js assets/ui
```

## Instantiate the shell

`UI/App.luau` creates the ScreenGui, router, and standard layout. The shell
stays mounted across routes. An instance of the app owns its resize listener
and the layout instances. Call `app:destroy()` when closing the shell.

```luau
local App = require(client.UI.App)
local app
app = App.new(playerGui, {
    onClose = function()
        app:destroy()
    end,
    routes = {
        initialRoute = "home",
        items = {
            { id = "home", text = "Home", route = "home" },
            {
                id = "supply",
                text = "Supply",
                route = "supply",
                icon = "icons/supply.png",
                rotation = -3,
                enabled = true,
                onSelect = function(item)
                    print(item.id)
                end,
            },
        },
    },
})
```

The default menu lives in `UI/Routes.luau`. Items appear in the supplied
order. Rotation is in degrees. `enabled = false` prevents button activation.
An icon path is relative to `assets/ui/`. The item's callback runs after
a successful click and receives the item. `App.new` also accepts a `theme`,
`pages` folder, or `layouts` table for other shells. To reuse just the menu,
call `DogTagMenu.new(parent, items, theme, assets, onSelect)`. Its container
is `menu.root`. Call `menu:resize(position, size, state)` from the host's
layout handler and `menu:destroy()` when finished. The optional menu-level
callback can return false to reject selection.

## Add and mount a page

The default Rojo client tree maps `src/client/Pages` to the `Pages` folder
next to `UI`. Create either `Pages/details.luau` or
`Pages/details/main.luau`. Sibling modules in a page folder can be required
from the entry point. The router loads the entry point on the first visit.
Add a menu entry when a route should appear in navigation.

```luau
local Controls = require(client.UI.Components.Controls)

return {
    layout = "standard",
    title = "Supply Details",
    mount = function(context)
        Controls.text(context.content, "Supply Details", "Heading1")
    end,
    unmount = function(context)
        -- Release page-specific state here. The scope releases tracked resources.
    end,
}
```

Each mount gets its own context with `router`, `assets`, `theme`, `layout`,
`content`, `route`, `params`, and `scope`. Parent page UI to `context.content`.
The router destroys that container on unmount. Use `context.scope:add(resource)`
for external instances, connections, tweens, animation tracks, and cleanup
functions. The scope releases them in reverse registration order, including
when a mount fails. Keep lifecycle functions synchronous and keep per-visit
state in the mount context.

Use `context.router:navigate("details", { itemId = "example" })` from an event
handler to open a route programmatically. It returns a success boolean and,
on failure, an error message. Routes outside the menu clear the menu selection.
A repeat visit to the current route with no params keeps the current mount.

## Layout and header

`Responsive.luau` measures the available GUI size and calculates proportional
menu sizing. The standard layout gives the panel the remaining width. The
menu scales tags at their source aspect ratio and scrolls when the available
height cannot accommodate practical tag sizes. Tag rotation is included in
the sizing calculation.

`Layouts/Standard.luau` owns the placement of `Components/Header.luau`,
the menu, and the panel. The header uses the Roblox top bar height and the
safe area to the right of its controls. On narrow screens it moves below the
top bar. The workspace starts two pixels below the header and uses the full
viewport width. The logo scales from its registry aspect ratio, with the
page title immediately beside it. A layout can reserve toolbar space using
the header toolbar frame’s `PreferredWidth` attribute in pixels. A layout
that reuses `Standard.new` can pass a third argument with `margin`,
`columnGap`, and `headerGap` overrides. The router supplies the
game title and the page’s optional `title` or menu label. Additional layouts
can be registered by name with `App.new`. A layout factory implements
`new(parent, options)` and returns `root`, `content`, `resize`,
`setSelected`, `setHeader`, and `destroy`. Pages use the same mount
contract across layouts.

## Design standards v1.0

These standards were approved in the UI Design Gallery. Production adoption is verified separately. The existing screen specs continue to govern functionality.

### Architecture and ownership

Reuse `src/client/UI/InteractionStyle.luau` for typography, spacing, control geometry and interaction styling, and `src/client/UI/Theme.luau` for named palettes and shell identity. Inspect existing APIs before extending them. Each token has one code owner; documentation mirrors the approved values. Shared factories/components consume semantic tokens, never screen-local copies. Do not build a parallel framework. Screen-specific artwork, tank paint, world markers and data visualizations are not generic control styling. Document exceptions and their rationale.

### Typography

Use Montserrat for proportional UI text and Roboto Mono for code, console and technical telemetry only. Roblox maps its legacy Gotham choices to Montserrat. The foundation uses `Font.fromName` with explicit family and weight. Confirm rendering on the target clients during native review. [Roblox supported font families](https://create.roblox.com/docs/reference/engine/datatypes/Font) and [legacy Gotham mappings](https://create.roblox.com/docs/reference/engine/enums/Font). Do not mix proportional families. Base sizes are Roblox UI offset units, not physical pixels.

| Token | Family | Weight | Size |
|---|---|---|---:|
| Heading1 | Montserrat | Bold | 26 |
| Heading2 | Montserrat | Bold | 20 |
| Heading3 | Montserrat | Medium | 16 |
| WindowTitle | Montserrat | Bold | 20 |
| TabLabel | Montserrat | Medium | 16 |
| ButtonLabel | Montserrat | Medium | 14 |
| Body | Montserrat | Regular | 14 |
| FieldLabel | Montserrat | Medium | 14 |
| Caption | Montserrat | Regular | 12 |
| FinePrint | Montserrat | Regular | 11 |
| Code | Roboto Mono | Regular | 14 |
| Telemetry | Roboto Mono | Regular | 12 |

Examples: H1 = Motor Pool; H2 = Installed Equipment; H3 = Device Configuration; Body = Select a program to load; Caption = 4 scanners mounted. FinePrint is nonessential metadata only. Never shrink critical labels to fit. Wrap or reflow instead. Use left alignment for prose and form labels, right alignment for comparable numeric columns, and centered button labels. Avoid unrestricted TextScaled; use centralized responsive rules.

### Named palettes

Use Engineering for configuration and technical tools; Military for Motor Pool and military-themed shell surfaces. Preserve existing chain/dog-tag artwork and screen-specific identity. Both themes use identical component geometry and interaction behavior. Set the named theme on the surface root before constructing children. Components inherit it during construction. Rebuild with the existing view state when changing themes. The legacy shell defaults and styling adapters remain in service until their screens are migrated.

| Semantic token | Engineering | Military |
|---|---|---|
| Window | #0C1726 | #1C241B |
| Panel | #132438 | #283325 |
| Card | #1B3047 | #35432E |
| Input | #091320 | #151D14 |
| Border | #34516D | #687458 |
| ControlBorder | #607C98 | #859273 |
| Hover | #28445F | #46573C |
| TextPrimary | #F1F5F9 | #F1F5E8 |
| TextSecondary | #A8BDD1 | #B9C1A5 |
| TextMuted | #8298AE | #9BA68A |
| PrimaryAction | #F59E0B | #C9A45C |
| OnPrimary | #111827 | #111827 |
| Selection | #0961AA | #4B6138 |
| OnSelection | #FFFFFF | #FFFFFF |
| DisabledSurface | #263546 | #343C30 |
| DisabledText | #8298AE | #9BA68A |
| Focus | #93C5FD | #E5C984 |

Shared semantic colors: Information #60A5FA; Success #4ADE80; Warning #FACC15; Danger #DC2626; DestructiveAction #B91C1C; PositiveAction #116832; OnDanger/OnPositive #FFFFFF. Modal backdrop #080F19 at 65% opacity. Status colors must also have text or icon cues. Device colors: Drivetrain #E56565; Turret #60A5FA; Weapon #FFA94D; Scanners #7BC96F. Preserve device associations across hardware, bus and related charts; do not use device color alone to indicate status.

Validate actual foreground/background contrast in both themes: target at least 4.5:1 for normal enabled text, 3:1 for large text and meaningful control boundaries. The implementation darkens selection, destructive and positive action fills so white stays readable during hover. ControlBorder is a brighter interactive outline and Border remains the decorative separator. Danger remains the original status accent. Status messages use TextPrimary beside a compact semantic mark. Group and align statuses; reserve a dismissible banner for a notification that needs an explicit dismissal.

### Geometry and spacing

| Token | UI offset units |
|---|---:|
| XXS | 2 |
| XS | 4 |
| SM | 8 |
| MD | 12 |
| LG | 16 |
| XL | 24 |

Use 12 units inside standard panels and cards, 16 for window content margins, 8 between related fields and adjacent actions, and 16–24 between major sections. An associated field label may use the tighter 4-unit label gap. Apply padding at the boundary that needs separation. Avoid adding it again to each nested pane. Keep small summaries in rows or compact cards, and use measured columns before adding vertical scrolling. Keep the approved type sizes.

Compact buttons are 28 units high with 8 units of horizontal padding per side. Use them for desktop toolbars, tabs, and inline engineering actions. Standard buttons are 36 units high with 12 units per side. Large and touch buttons are 48 units high with 12 units per side and a minimum target of 48 × 48. Desktop inputs and dropdowns stay 36 high; touch fields are 48 high. The normal control corner radius is 4–6 units, with 6 used by the shared button factory. Icon-only buttons are normally square. Standard text buttons measure their labels horizontally and constrain height independently. Equal-width state comparison columns and aligned full-width form inputs are intentional.

Window radius is 10, card radius 8, border 1, scrollbar 6. Checkbox marks use 18 units and icons 16 or 20. Use the shared artwork assets for icons. Keep glyph alignment separate from target size.

### Button catalog

| Variant | Fill | Text | Examples |
|---|---|---|---|
| Primary | PrimaryAction | OnPrimary | Save, Apply, Continue |
| Secondary | Card, ControlBorder stroke | TextPrimary | Cancel, Back, Close |
| Selection | Selection | OnSelection | Active tab, selected item |
| Positive | PositiveAction | OnPositive | Run, Start |
| Destructive and Stop | DestructiveAction | OnDanger | Delete, Discard |
| Icon | Card, ControlBorder stroke | TextPrimary | Plus, Minus, Undo, Redo, Close |
| Disabled state | DisabledSurface | DisabledText | Unavailable action |

Stop is a dedicated execution action using the danger treatment, but is not automatically a destructive data operation and need not prompt for confirmation. Standard button labels use the approved 14 medium type token. Icon button has accessible name and tooltip where appropriate. Use intrinsic label width plus padding; avoid oversized stretched buttons except intentional full-width layouts. One primary action per action group. Place primary action at trailing edge, secondary actions before it. Wrap or stack on compact screens without changing semantics.

States: normal = role tokens; hover = centrally blend fill 10% toward white; pressed = blend 12% toward black; focus = 2-unit Focus outline, visible independently of hover; disabled = disabled tokens and no activation. Selected is persistent, not hover. Validate contrast in all states and tune centrally. Touch must not depend on hover; controller focus must be visible.

### Window catalog

#### Workspace

For Configure Tank, Motor Pool, editor tools and complex configuration. Title bar 44 on desktop with room for the touch close target on larger controls, optional compact tab strip with scrollbar allowance, content padding 16, optional footer 56. Window background, 1-unit border, radius 10. Title left, optional contextual metadata, one close control right. Drag via title bar where appropriate, clamp to usable viewport. Keep shell dimensions and position stable when changing tabs. Content owns scrolling; header and footer stay accessible. Hide footer when no actions/status are needed; do not leave an empty bordered bar. Tabs use TabLabel, selection token and consistent padding; compact layouts scroll or reflow navigation. No duplicate window headers inside tab content. Size constraints must derive from usable content, not arbitrary minimums.

#### Modal

For confirmations, warnings, errors and short selections. Centered, suggested desktop width 420, constrained to safe viewport with content scrolling if needed. Same typography, border, radius and controls as workspace. Title bar 44; body padding 16; action area minimum 56, grows for wrapped actions. Dim backdrop, block underlying input, trap focus and restore focus on dismissal. Escape/Back maps to safe cancel where permitted. Do not stack unrelated modals. Example: Unsaved Changes / You have unapplied changes to this tank. / Cancel | Discard | Apply & Close. Cancel preserves draft; discard explicitly restores prior state; apply closes only on successful validation and persistence.

Full-screen routes and HUDs share tokens and controls. The application shell mounts independently of any Workspace or Modal. It owns persistent navigation. Individual pages own content and local workflow actions.

### Composition and density

Use a bounded content width, intrinsic action widths, and enough room for the most important work. Full-width controls are appropriate for form fields, deliberate list selections and similar aligned input surfaces. Keep primary actions trailing within their group. Keep persistent case, tabs, toolbars and footer actions outside body scrolling. Use offsets for standard control sizes and measure the rendered `AbsoluteSize` when reviewing. Avoid `UIScale` on layouts using the shared measured patterns. If a legacy ancestor scales them, check the effective target and reflow or raise the logical target before enabling touch. The gallery's size examples read live button `AbsoluteSize.Y` and report any difference from the target. Desktop samples remain visible in the compact gallery for comparison. Verify those readings in Studio before approving density. The shared control constraint holds height at the selected token and automatic sizing acts on width only.

| Pattern | Desktop composition | Compact behavior |
|---|---|---|
| Master/detail | Narrow selector beside the selected record, with actions in the detail pane. | Reflow in reading order or open a detail pane with explicit Back. Preserve selection. |
| Card grid | Several columns with legible minimum widths and matching gutters. | Reduce column count before narrowing cards below their useful width. |
| Two-column configuration | Main controls alongside context, preview or device details. | Stack below the sum of the panes' minimum widths. |
| Source and console | Source has the larger pane. Output and status remain visible alongside it. | Stack or switch panels without losing source, console, or execution state. |
| Settings form | Group short related controls in measured columns. Keep labels above their associated inputs and validation close to the field. | Stack by field group in reading order. |
| Modal dialog | Brief body with a persistent, trailing action row. | Wrap the action row at the available width. Scroll the body only when needed. |
| Horizontal action toolbar | Intrinsic control widths, consistent gaps and one primary action per group. | Wrap controls without breaking their order. Keep navigation distinct from actions. |

The Motor Pool Equipment workspace and the gallery’s **Equipment Layout** example use `Controls.masterDetail` and `Controls.selectionRow`. Full-width selection rows align records in each list. The selected Military tab uses the Selection fill and a brass underline. On compact screens, keep the category selection when showing the detail pane and provide a Back action within it.

The multiline selection row used for equipment candidates grows vertically as text wraps. It uses the standard Large control height as a minimum and the extra-small spacing token for vertical padding. Selection, focus and activation use the existing row behavior.

`Controls.split`, `grid`, `column` and `toolbar` compose the approved Workspace and Modal styles. Tabs keep the approved selection colors and add an underline for persistent selection. Dropdowns show an indicator, checkboxes pair a box with a selectable label, and sliders show a thumb and numeric value. The gallery bus series pairs each device with a color and percentage. Sliders may format the reading in domain units and expose an update callback so a paired numeric field can update the thumb without re-running the change handler. Terrain paint uses this for stud radii. Existing Bus Configuration and Device Configuration retain their specialized runtime behavior.

### Persistent application navigation

The BattleWorks case is the universal access point. Expanded navigation displays the real chains and dog tags in a dedicated left rail. Retracted navigation parks them in the case and returns the rail space to the activity. The case stays visible and toggles presentation in both states. On constrained surfaces and active gameplay the expanded rail is an overlay, with priority inside its own region. Keep essential controls clear of the case and prevent clicks in the rail from reaching the activity beneath it. A modal has precedence over the rail and case.

The shell owns positioning, animation, layering, input gating and focus. Routes declare a preferred initial state and own their leave policy. Toggling only changes presentation. It never changes routes, exits gameplay, stops BW, or discards drafts. Choosing a destination invokes the existing leave or confirmation path. The accepted transition then applies the destination route's preference. Cancel preserves the active route and work. Individual screens do not add a second global menu. Local Back, Close, or return-to-activity actions retain their domain meaning.

`UI/App` uses the persistent case for the routed player shell. `UI/LegacyCase` attaches the same layout to Classic and Innovation Lab through their existing screen manager. The World Editor uses its local tools and File menu across the available safe-area viewport. File → Leave Editor retains its leave-confirmation contract. See [route defaults and ownership](APPLICATION_SHELL.md#persistent-navigation-route-audit).

### Shared components and examples

The shared slider supports an optional commit callback on pointer release or step activation for controls that preview changes continuously. Use or consolidate production components for text, buttons, icon buttons, workspace, modal, tabs, cards, form fields, dropdowns, sliders, checkboxes, scroll panels, status indicators, notifications and tooltips. Names are conceptual, not required new modules.

- Installed hardware: use compact rows with registered icons, component names, and installed equipment. Put Change or Configure beside eligible equipment. Display read-only rows as text, and disable Apply for a clean configuration.
- Programs: browse saved programs with names, revisions, compatibility, a selected state, and meaningful empty results. Use Program loads in place; Edit in BW Code opens the selected source. Working file actions live in BW Code.
- BW Code: File and Edit menus sit beside the program name and unsaved state. Use proportional labels and mono source/console. Run and Stop remain in the shared footer. Compact switching retains both panes and the draft.
- Bus: preserve segmented allocation and device colors; stack columns when narrow; sliders and numeric values remain accessible.
- Form field: label above control, optional helper below; validation message near field; no placeholder-only label.
- Scroll panel: consistent scrollbar, no hidden inaccessible controls; avoid nested scrolling where practical.
- Status: concise label plus icon/color; notifications must not obscure critical controls.

### Navigation and responsive behavior

Back returns to previous route; Close dismisses; Cancel abandons the current operation without committing; Save persists; Apply commits configuration. Preserve existing semantics and document exceptions. Protect unsaved changes on every relevant dismissal path, including keyboard/controller shortcuts. Prevent manual gameplay input leaking through focused configuration UI; preserve autonomous BW execution behavior unless explicitly specified otherwise.

Test desktop 1920x1080 and 1280x720, compact landscape 844x390 and portrait 390x844 where supported. Respect Roblox safe areas and reserved controls. Use available space, not device name, to choose layout. Never clip essential controls, overlap touch targets, or reduce critical text below approved size. For unsupported orientations provide an explicit usable fallback. Verify keyboard, mouse, touch and controller navigation. Maintain focus and draft state on tab switches.

### Production component gallery and approval

In Studio, start Play and open Home → **UI Design Gallery**. The entry is Home-scoped and requires the existing server Arena developer grant. The gallery opens above the active BattleWorks shell. Any startup error appears on Home and is logged in Studio Output. If it is missing, add or update the `ArenaDeveloperUserIds` StringValue under `ServerStorage/BattleWorksStudio` with your Studio test user ID, then restart Play. The gallery uses the production Controls and Windows factories with representative Programs, Hardware and Bus examples, an Engineering/Military selector, a desktop example and a 390-unit compact workspace. **Shell & Navigation** uses the production case, chains and dog tags and offers expanded page, retracted gameplay, retracted workspace, gameplay overlay, compact and modal presets. **Spacing & Density** shows token lengths, measured buttons, a structured form, panel and card spacing, paired desktop and touch toolbars, and a Bus Configuration workspace with shared header and footer. The desktop Shell & Navigation example fills the available gallery body with a Personnel page beside the reserved rail. The gameplay preview uses the real tank renderer with a simulated BW clock. It exercises presentation without starting a real match or BW execution. Native emulation is required to verify both portrait and landscape safe areas. The icon button uses the existing registered editor atlas and falls back to its short text label if the registry has no image. The atlas asset is present in the registry. Verify actual image loading in Studio.

### Compliance and delivery gates

`node --test tests/ui-design-system.test.js` checks the legacy baseline, modeled button/text/focus contrast and gallery entry wiring. Checker group 106 exercises the production factories with deterministic stand-ins for theme inheritance, font selection, touch size, disabled activation, tab selection, and modal focus restoration. The guard tracks common literal style assignments and raw controls per file and signature, so moving line numbers does not change the baseline. The four token and factory modules are exempt. Reviewed exceptions for artwork, gameplay colors or data visualization belong in this document and the baseline. This lexical check supplements review of computed values, dimensions and dynamic factories.

The approved gallery remains the reference for new and migrated surfaces. Verify native keyboard and controller focus, modal Cancel/Discard/Apply, pointer drag, touch, icon loading, tab scrolling and the existing dog-tag navigation before signing off. See the [UI delivery plan](APPLICATION_SHELL.md#ui-consistency-audit-and-delivery-plan).


### Production adoption

The bold 48-point Countdown token and shared `Controls.countdown` card show server deadlines in public Arena and the Arena-origin Motor Pool workspace. The card precedes the stage actions, and the ballot cards stack at compact widths. The Motor Pool countdown stays above the configuration workspace.

Military covers Home, Motor Pool, Campaign, Arena lobbies, player profile, progression, and match results. Engineering covers Configure Tank, program management, hardware, buses and devices, code, the guide, and technical HUD readouts. Existing positioned controls use `InteractionStyle.paintAction` to adopt shared state colors and focus without replacing their callbacks or hit areas. New composed surfaces use Controls and Windows directly. Preserve authored branding, data-visualization colors, native Roblox chat and the World Editor's specialist controls. The gameplay marker inspector uses the shared secondary button for the two-state vertical positioning choice and reuses the existing scrollable Contact Effects controls for scoring zones. The configuration-driven design-system refactor is post-MVP technical debt.

Arena team accents are gameplay data colors owned by the shared `ArenaTeams` module: alpha uses light blue (#82C7FF), bravo uses amber (#FFD082), and additional team IDs use deterministic colors. Scoreboard entries, tank nameplates, and the bottom control HUD share these accents and display team names in text. The local score entry includes YOUR TEAM. Health bars retain their existing health-dependent green and red. Team markers also use the shared palette.

Paint swatches and color samples show their exact value in every interaction state. Focus and selection are shown on the border. Fleet Themes and individual tank paint use the same Custom color picker.
