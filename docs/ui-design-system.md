# UI design system

This guide is the implementation reference for `src/ui/`. The approved visual and interaction direction is mobile-first, local-first, and focused on reading and continuing a story. It follows [ADR-0010](adr/0010-native-css-tokens-and-top-layer-ui-architecture.md) and the accepted UI-06 specification, including its v1.1 corrections.

## Boundaries

- Keep story orchestration, model configuration semantics, diagnostics redaction, concurrency behavior, and storage formats in `src/harness/`. UI work must not change `src/harness/` or local story schemas unless a ticket explicitly requires it.
- Presentation-only preferences may use `localStorage`; they must not duplicate story or model state.

## Tokens and type

- Default text size is `16px`; narrative line height is about `1.78`. Use shared radius and font tokens; keep ordinary primary actions monochrome and reserve the fiction accent for story structure and focus.
- Interactive targets should be at least `44×44px`. Prefer `100dvh` with a `100vh` fallback and apply safe-area insets to full-height and bottom-fixed regions.

| UI role | Tokens to use |
| --- | --- |
| Reading canvas and surfaces | `--bg-canvas` for the page, `--bg-surface` for grouped controls, `--bg-surface-elevated` for raised cards, `--bg-surface-hover` for hover and selection, `--bg-drawer` and `--bg-scrim` for the drawer and backdrop |
| Text and borders | `--text-primary` for content, `--text-secondary` for readable supporting copy, `--text-muted` for subdued metadata after checking contrast, `--border-hairline` and `--border-strong` for separators and stronger boundaries |
| Story and actions | `--bg-user-bubble`, `--border-user-bubble`, `--text-user-bubble` for player actions, `--action-primary-bg` and `--action-primary-fg` for the main action, `--accent-fiction` and `--accent-fiction-soft` for branches, selection indicators, and focus |
| Status | `--status-ok`, `--status-warn` / `--status-warn-soft`, `--status-danger` / `--status-danger-soft`, and `--status-diag-fg` / `--status-diag-bg` for diagnostic notices |

## Components and overlays

- Default icon styling: `strokeWidth={1.75}`, with sizes of `16px` for inline actions, `18px` for rows, and `20px` for top navigation.
- Use `ModalDialog`, `SheetDialog`, and `DrawerDialog` for native dialogs. Use `OverlayPageShell`, `InsetGroup`, and `BannerAlert` for shared page layout and feedback.
- Keep drag handling on a dedicated handle. Do not intercept vertical gestures in a dialog's scrolling content.
- Prefer semantic controls and labels. `data-testid` values represent stable E2E behavior; visual class names are free to change.

### Screen patterns

| Need | Pattern and reference |
| --- | --- |
| App navigation | Follow [LibraryDrawer](../src/ui/LibraryDrawer.tsx) and [TopBar](../src/ui/TopBar.tsx): mobile drawer below `960px`, collapsible `288px` desktop sidebar at `960px+`. |
| Standalone page or multi-step flow | Use [OverlayPageShell](../src/ui/primitives/OverlayPageShell.tsx); follow [SettingsPage](../src/ui/SettingsPage.tsx) for grouped rows and [DeepSeekImportPanel](../src/ui/DeepSeekImportPanel.tsx) for step progress and a single primary footer action (`640px` max content width). |
| Details alongside the story | Use [SheetDialog](../src/ui/primitives/SheetDialog.tsx); follow [CompanionSheet](../src/ui/CompanionSheet.tsx): bottom sheet below `768px`, `440px` right rail on wider screens. |
| Short focused action or confirmation | Use [ModalDialog](../src/ui/primitives/ModalDialog.tsx); follow [DeepSeekSetupWizard](../src/ui/DeepSeekSetupWizard.tsx) or [DiagnosticsPreview](../src/ui/DiagnosticsPreview.tsx) for closing, focus return, and safe interaction during active runs. |

## E2E selectors

Preserve the established `app-topbar`, `library-drawer-trigger`, `desktop-library`, `story-list-item`, `story-menu-trigger`, `story-select-button`, `welcome-view`, `settings-page`, `story-tree-sheet`, import, BYOK, diagnostic, and turn `data-testid` contracts (issue #43 v1.1). Update E2E paths to use visible controls when navigation changes.

## Visual acceptance matrix

Before a release, inspect all six combinations below for clipping, horizontal overflow, contrast, and safe-area overlap:

| Theme | Mobile | Desktop |
| --- | --- | --- |
| Light | `390×844` | `1280×800` |
| Dark | `390×844` | `1280×800` |
| Warm | `390×844` | `1280×800` |
