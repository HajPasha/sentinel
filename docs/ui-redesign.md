# RC.2 · UI redesign

[Roadmap](../architecture.md#release-roadmap) · [Interactive storyboard](ui-storyboard.html) · [English and Persian preview](ui-comparison.png) · [Review checklist](release-review.md)

**Review in progress.** Navigator (B) is the preferred starting point. The adaptive behavior, palette, menu contents and order still need a decision. A dedicated renderer is an option if it preserves consistency. The installed interface stays unchanged and step 3 of the release review remains on hold.

![One shared swap decision across Navigator, Focus and Plain](ui-layouts.png)

## Reproduce the problem

- [Guided setup](../src/modules/system.sh) calls [package maintenance and tool selection](../src/modules/packages.sh), then [timezone](../src/modules/timezone.sh). Those are the three questions. The other actions live in the [main menu](../src/core/ui.sh). There is no hidden next page.
- [Dialogs](../src/core/dialog.sh) use Whiptail for English and a native renderer for other languages. The wide system summary also depends on English. This changes layout, key hints and the information available.
- On the reported Bitvise xterm session, Persian letters appeared separated and the words were hard to read. A prior Android success cannot establish compatibility across clients. Test layout parity and script rendering separately. The user’s terminal image and identifying details are excluded.

## Try the storyboard

Download [ui-storyboard.html](ui-storyboard.html) with **Download raw file** and open the saved file in a browser with JavaScript enabled. The file is self-contained. No installer, server, credentials or network connection is required. The surrounding review controls are in English. The simulated terminals share bilingual content and selections.

1. **Adaptive** shows a single decision at three terminal settings. Start at **08 · Swap & memory**, choose **Both** and select row 2 in Persian. Check the same row in English, including the path and row number.
2. **Resize** lets you change simulated columns and rows independently. Compare 80 × 24 with 79 × 24 and 80 × 23. Only the first has enough space for the chapter list. Turn on **Limited terminal** for Plain at any size. Restore 80 × 24 and turn it off. Your row should stay selected throughout.
3. **Palettes** shows all six themes using Navigator. Use **11 · SSH access** to compare the warning, selected option, secondary text and port. Select a theme name to open it in Resize. Try the phone preset and switch languages again. Plain always stays monochrome.
4. Open **14 · Plan** to revisit the row. Use **S** on that question to skip it. The request should disappear. The board tracks topics to review. A real plan must show exact changes and dependencies.
5. Choose **Start at home** and follow Guided setup. Click a row to highlight it, then use the footer to select it. Arrow keys, numbers 1–9, Enter and Escape work when the terminal has focus. Browser controls keep their normal keyboard behavior. **Reset example** clears the choices.

The outer Back and Next controls browse the 19 frames in order, including alternative paths. Inside the terminal, Back follows navigation history. Trial, success and recovery are independent illustrations. The countdown is static. No commands run, no key is requested and nothing survives a reload. Browser width arranges the preview cards. The simulated terminal dimensions determine the layout within each card.

## Compare palettes

![Six Navigator previews of the same access warning and port number](ui-palettes.png)

| Palette | Background | Selection | Warning |
| --- | --- | --- | --- |
| Emerald | `#101C26` | `#65E8C0` | `#F6CB75` |
| Glacier | `#0B1930` | `#6DCCFF` | `#FFBF6B` |
| Iris | `#1C1832` | `#BBA2FF` | `#FFCF80` |
| Saffron | `#211D19` | `#FFC25B` | `#FF9D87` |
| Rose | `#291A26` | `#FF98B3` | `#FFDA7E` |
| Paper | `#FAF8F1` | `#1853A0` | `#903412` |

Glacier opens first to compare cool selections with warm warnings. Emerald is the original reference. Paper offers a light background. The browser illustrates intended colors. Test each surviving design with terminal color overrides and reduced or disabled color. Keep the text cursor, numbering, warning symbol and wording usable independently of color.

## Choose a layout

| Direction | Useful when | Trade-off |
| --- | --- | --- |
| A · Focus | A phone or a first walkthrough needs space for one decision | Jumping to another section takes an extra action |
| B · Navigator | A wide terminal can show all sections and the active step | Less room for long labels or values |
| C · Plain | Color or drawing support is limited | Less visual separation, so cursor and numbering matter |

**Proposed default** — B at 80 columns and 24 rows or larger, A below either threshold, C on request or when full-screen drawing is unreliable. Keep all three on the same screen model. Use one rendering path per terminal capability, selected independently of language. Retain the current CLI and automation contracts.

![Side-by-side browser illustration of the same active row, progress, controls and chapter in English and Persian](ui-comparison.png)

## Renderer decision

Keep the single-command entry point. A separate terminal component may handle presentation and input if it can pass the same navigation, language, resize and recovery checks as the built-in path. Leave planning, validation, privilege handling and execution with the existing engine. The renderer returns only known action IDs and validated inputs. If it is unavailable or stops mid-dialog, preserve safe choices, discard confirmation and offer Plain or exit. No dependency or production renderer has been selected.

## A proposed guided path

These frames group decisions. Each group can open a detailed module. Show unavailable items with a reason. Keep planned features visibly unavailable until implemented and tested.

| Frames | Proposed sequence | Required behavior |
| --- | --- | --- |
| 01–02 | Home → inspection | Show host, OS, resources, access checks and display calibration. Offer Guided, single task, recovery, preferences and profiles |
| 03–05 | Timezone → DNS → mirrors | Default to Keep. Explain the external timezone picker. Ask before contacting providers. Separate availability and speed from choosing a mirror |
| 06–07 | APT maintenance → tools | Preserve every existing package group in the detailed picker. Preview implicit refreshes, restarts and irreversible actions |
| 08–09 | Swap and memory → network | Distinguish managed and external files. Explain disk requirements. Obtain consent for any external diagnostic |
| 10–13 | Administrator → SSH → firewall and Fail2Ban → hardening | Review prerequisites and pending requests. Keep each access trial interactive. Offer logging and audit details separately |
| 14–15 | Plan → confirmation | Show current and proposed values, skips, dependencies, backups, irreversible work and recovery. Let the user edit one decision. Recheck state before applying. Default to cancel |
| 16–18 | Trial → result → recovery | Demonstrate a separate access trial, independent rollback timer, new login check and backup inspection. Never carry consent between trials |
| 19 | Choose a task | Reuse the same module screens for maintenance. Preserve a direct path to diagnostics, audit, language, profiles and restore |

## Interaction contract

- Each screen has a stable ID, breadcrumb, question, supporting facts, ordered action IDs, safe default, active row and visible key hints. Translate the labels. Compare resulting structured plans across all catalogs. Keep external tool output clearly marked.
- Keep position, scroll, draft choices and Back history in memory across language switches, terminal resizing and returns from a module. Skip resets the current decision. Warn before discarding work. Fresh entry to consent always starts at decline.
- Save only explicit display preferences and [supported profile fields](automation.md) on request. Re-detect the host and re-plan on import. Never restore secrets, approval, a stale plan or a pending access trial from preferences.
- At 36 × 14, prioritize the question, current value, focused action and controls. Page long content. Provide a visible way to read all warnings before approval. Below that size, pause changes and show resize, plain mode and exit options. A resize or disconnect cannot authorize a change.
- Use logical UTF-8 by default. Offer a readable sample with Persian and mixed values, an optional compatibility preview and an always-reachable English fallback. Do not reverse strings blindly. Isolate values such as `22/tcp`, `/swapfile` and hostnames. A client font such as Vazirmatn can improve shape coverage. Font choice alone cannot guarantee ordering and joining.

## Acceptance matrix

All terminal rows below are **pending** for RC.2. The browser approximates terminal dimensions. It cannot certify actual cell widths, key sequences, character shaping or signal handling.

| Test surface | Coverage before approval |
| --- | --- |
| Bitvise xterm on Windows and the Android SSH client | Compare both language directions, compact controls and mixed text with a fluent reader. Capture sanitized before and after results |
| Windows Terminal, GNOME Terminal, Konsole and macOS Terminal | Record client and OS versions, font, locale and terminal type. Repeat directly over SSH and through tmux where applicable |
| Automated pseudo-terminals | Sweep 36 × 14, 60 × 20, 80 × 24 and 120 × 32, intermediate sizes, one row or column below each boundary, repeated resize, loss of color and interrupted input |
| Catalogs | English, Persian, [Korean template](translation.md), wide and combining characters, long translations and missing-label fallback. Exercise confirmations, errors, cancellation, rollback and recovery |
| Disposable guests | Check navigation never mutates the system, compare plans across languages and layouts, then test approved changes, interruptions, stale state and access recovery separately |

Record exact revision, dimensions, path, expected result, observed result and remaining gaps in the [evidence log](evidence.md). Treat unreadable warnings, a changed default, hidden navigation, incorrect action IDs or a lost recovery path as release blockers. Require maintainer design approval before implementing the selected direction and renewed release review before publishing.

## Design references

Reviewed 2026-12-13. The breakpoints, keyboard shortcuts and workflow are Sentinel design choices.

- [Unicode UAX #9](https://www.unicode.org/reports/tr9/) describes bidirectional ordering and isolation. Keep machine values separate from surrounding prose.
- [Unicode UAX #11](https://www.unicode.org/reports/tr11/) discusses width properties and limitations for terminal emulators. [wcwidth(3)](https://man7.org/linux/man-pages/man3/wcwidth.3.html) describes locale-dependent column counts. Test rendered strings on actual clients.
- [ncurses resizeterm](https://invisible-island.net/ncurses/man/resizeterm.3x.html) describes resize handling. Recompute the screen from retained state after a size change. Renderer implementation remains open.
