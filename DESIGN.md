---
name: Nourlo
description: A calm, friendly iPhone companion for meals, groceries on a budget, calorie tracking and workouts, led by Nourlo, a smiling breakfast-bowl mascot.
colors:
  # Default theme "Nourlo Pink". Light value first; dark values in the Colors section.
  ink: "#111111"
  ink-secondary: "#6E6E73"
  ink-tertiary: "#808085"
  surface: "#FFFFFF"
  canvas: "#F8F4F2"
  fill: "#EFE8E6"
  hairline: "#ECE5E2"
  accent: "#DD8C96"
  on-accent: "#111111"
  accent-soft: "#F4DAD4"
  accent-tint: "#F6E1E3"
  danger: "#B4535F"
  rhino: "#1C1C1E"
  ring-protein: "#1A9A80"
  ring-carbs: "#2F8DE4"
  ring-fat: "#9A6BE0"
typography:
  screen-title:
    fontFamily: "SF Pro (system), Dynamic Type Large Title"
    fontSize: "34pt"
    fontWeight: 700
  section-title:
    fontFamily: "SF Pro (system), Dynamic Type Title 3"
    fontSize: "20pt"
    fontWeight: 600
  stat-value:
    fontFamily: "SF Pro Rounded or SF Pro, monospaced digits, Title 2"
    fontSize: "22pt"
    fontWeight: 700
  body:
    fontFamily: "SF Pro (system), Dynamic Type Body"
    fontSize: "17pt"
    fontWeight: 400
  caption:
    fontFamily: "SF Pro (system), Dynamic Type Footnote"
    fontSize: "13pt"
    fontWeight: 400
  onboarding-question:
    fontFamily: "SF Pro Rounded, Dynamic Type Large Title"
    fontSize: "34pt"
    fontWeight: 700
rounded:
  chip: "12pt"
  tile: "16pt"
  card: "20pt"
  sheet: "28pt"
  pill: "999pt"
spacing:
  xs: "4pt"
  sm: "8pt"
  md: "12pt"
  lg: "16pt"
  xl: "24pt"
  xxl: "32pt"
components:
  button-primary:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.on-accent}"
    rounded: "{rounded.pill}"
    height: "52pt"
    typography: "Headline"
  card:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.card}"
    padding: "{spacing.lg}"
  option-row:
    backgroundColor: "{colors.surface}"
    rounded: "{rounded.card}"
    height: "68pt"
    padding: "12pt 16pt"
  chip:
    backgroundColor: "{colors.surface}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
    height: "36pt"
  chip-selected:
    backgroundColor: "{colors.accent-tint}"
    textColor: "{colors.ink}"
    rounded: "{rounded.pill}"
---

# Nourlo design system

This is the design system of the Nourlo iPhone app (SwiftUI, iOS 17+). The values below are the
ones the code uses today. The source of truth is the code; this document describes it so designers,
developers and AI agents make new screens that look and behave like the existing ones.

| What | Where in the code |
| --- | --- |
| Spacing, corner radii, shadows, type roles, motion | `smartmarket/Utilities/Theme.swift` |
| Colour tokens | `smartmarket/Utilities/Color+Brand.swift` |
| The 8 colour themes | `Shared/NourloTheme.swift`, `smartmarket/Utilities/ThemeStore.swift` |
| Cards and surfaces | `smartmarket/Utilities/ViewModifiers.swift` (`premiumCard`) |
| Buttons and press feel | `smartmarket/Components/AppButtons.swift` |
| Onboarding frame and option rows | `smartmarket/Components/OnboardingScaffold.swift` |

## Overview

**Personality: a quiet pantry with one friendly face.** The interface is calm and mostly neutral:
near-black ink on a warm off-white canvas, white cards, generous space. Colour is spent in two
places only: the theme accent on the main action and on things that fill up (rings, budget bars,
ticks), and Nourlo, the animated breakfast bowl that greets people, guides them and opens quick
actions. Nourlo is the signature element; everything around it stays restrained.

**Principles**

1. **One job per screen.** Onboarding asks one question per screen; Home shows what to do next: one
   hero (today's calories), the next meal, one grocery line and one optional line.
2. **Native first.** System tab bar, navigation stacks, sheets, lists, SF Symbols and the system font.
   Custom components keep the size, placement and behaviour people expect from iOS.
3. **The accent means "act" or "progress".** Never decoration, never body text.
4. **Readable by everyone.** Dynamic Type everywhere, WCAG AA contrast in every theme and both
   appearances, VoiceOver labels on every icon-only control, Reduce Motion respected.
5. **Speaks the person's language.** Nine languages including right-to-left Arabic; text is never
   baked into images.

## Colors

All colours are named tokens that adapt to light and dark mode. Views never use a hex value
directly, and themed tokens are never cached in a `static let` (they must redraw when the theme
changes).

### Neutrals (the same in every theme)

| Token (code name) | Light | Dark | Role |
| --- | --- | --- | --- |
| Ink (`labelPrimary`, `brandPrimary`) | `#111111` | `#F4ECE9` | Titles, body text, icons, dark buttons |
| Secondary ink (`labelSecondary`) | `#6E6E73` | `#A1A1A6` | Supporting text, captions, units |
| Tertiary ink (`labelTertiary`) | `#808085` | `#86868B` | Chevrons and disclosure marks only (see contrast) |
| Surface (`surface`) | `#FFFFFF` | `#151516` | Cards, rows, sheets |
| Elevated surface (`surfaceElevated`) | `#FFFFFF` | `#1C1C1E` | Floating panels |
| Rhino (`rhino`) | `#1C1C1E` | `#1C1C1E` | Toasts and dark overlays |
| Danger (`brandDanger`) | `#B4535F` | `#F0A0AA` | Destructive actions and errors, always with a label or icon |

### Theme colours (default: Nourlo Pink)

| Token (code name) | Light | Dark | Role |
| --- | --- | --- | --- |
| Accent (`dullPink`) | `#DD8C96` | `#DD8C96` | Main button fill, selected chips, badges |
| On accent (`onAccent`) | `#111111` | `#111111` | Text and icons on the accent |
| Progress (`progress`) | `#DD8C96` | `#E89DA6` | Rings, budget bars, ticks: things filling up |
| Soft (`almond`) | `#F4DAD4` | `#F4DAD4` | Pale accent drawn on Rhino (toasts, welcome title) |
| Tint (`brandLight`) | `#F6E1E3` | `#3A2830` | Selected-chip and highlight backgrounds behind ink |
| Canvas (`surfaceGrouped`) | `#F8F4F2` | `#000000` | Screen background |
| Fill (`surfaceSecondary`, `progressTrack`) | `#EFE8E6` | `#2C2C2E` | Tracks, icon tiles, secondary fills |
| Hairline (`hairline`) | `#ECE5E2` | `#303033` | Card borders, dividers |
| Switch track (`switchTrack`) | `#D7D1CF` (fill × 0.9) | `#48484A` | The off track of the `.spring` switch, so its shape shows on a card in both modes |

**Macro rings** on Home: calories use the accent; protein mint `#1A9A80` / `#6FE0C8`, carbs sky
`#2F8DE4` / `#6FB7FF`, fat violet `#9A6BE0` / `#C9A2FF`. A ring changes colour only in a theme
whose accent would clash with it.

### The 8 themes (Profile › Appearance)

Only the accent and its tints change; ink, danger and the dark surfaces stay the same.

| Theme | Accent light / dark | On-accent |
| --- | --- | --- |
| Nourlo Pink (default) | `#DD8C96` | `#111111` |
| Ocean Blue | `#4F92E3` / `#6FA9F0` | `#0A0A0A` |
| Forest Green | `#4E9F68` / `#69B985` | `#0A0A0A` |
| Graphite | `#2C2C2E` / `#D1D1D6` | `#FFFFFF` / `#111111` |
| Sunset Orange | `#EE8A4E` / `#F49C64` | `#111111` |
| Royal Purple | `#7D5BD3` / `#B39CF2` | `#FFFFFF` / `#111111` |
| Teal | `#2AA19C` / `#4BC0BA` | `#0A0A0A` |
| Berry Red | `#C0354D` / `#EE7C8C` | `#FFFFFF` / `#111111` |

### Contrast (computed, WCAG 2)

| Pair | Ratio | Use |
| --- | --- | --- |
| Ink on canvas, light / dark | 17.3:1 / 18.0:1 | All text |
| Ink on surface, light / dark | 18.9:1 / 15.7:1 | All text |
| Secondary ink on surface, light / dark | 5.1:1 / 7.1:1 | Small text allowed |
| Secondary ink on canvas, light | 4.6:1 | Small text allowed |
| Tertiary ink on surface, light | 3.9:1 | **Not for text under 18 pt**: chevrons and marks only |
| On-accent on accent (Nourlo Pink) | 7.4:1 | Button labels |
| Accent on canvas (Nourlo Pink) | 2.3:1 | **Never text or a lone meaning carrier**: fills and rings only |
| Danger on surface, light / dark | 4.8:1 / 9.0:1 | Error text |

`ThemeTests` checks AA contrast for every theme's on-accent pair; keep it passing when adding a theme.

## Typography

**One family: San Francisco (the system font)**, always through Dynamic Type text styles so text
follows the reader's size setting. SF Pro Rounded is used for display moments (onboarding
questions, big numbers, the welcome wordmark). No other typefaces.

| Role (code name) | Style | Default size | Use |
| --- | --- | --- | --- |
| Screen title (`screenTitle`) | Large Title, bold | 34 pt | Top of a main screen ("Today") |
| Onboarding question | Large Title, rounded, bold | 34 pt | One question per onboarding screen |
| Section title (`sectionTitle`) | Title 3, semibold | 20 pt | Card and section headings |
| Stat value (`statValue`) | Title 2, bold, monospaced digits | 22 pt | Calories, prices, totals |
| Body (`bodyText`) | Body | 17 pt | Running text, list rows |
| Headline | Headline | 17 pt semibold | Button labels, row titles |
| Caption (`captionText`) | Footnote | 13 pt | Supporting text, footers |
| Fine print | Caption / Caption 2 | 12 / 11 pt | Credits and units only; 11 pt is the floor |

Rules:

- Numbers that line up in columns or change in place use monospaced digits.
- Values use thousands separators in the reader's locale ("12,631 kcal").
- Onboarding caps Dynamic Type at accessibility size 1 so a screen never needs scrolling; everywhere
  else layouts survive the largest sizes.
- Sentence case for every label, button and title ("Log food", "Add to list"). "At home" and "To buy" are place names: "Put At home", "Nothing At home yet".

## Layout

- **Spacing scale (4-pt):** 4, 8, 12, 16, 24, 32. 16 is the default screen and card padding; 24
  separates sections; 32 is hero spacing. No one-off values.
- **Screen margins:** 16 pt on main screens, 24 pt on onboarding.
- **Navigation:** the system tab bar, each tab's icon with its name under it (Home, Meals, Shop,
  Train, translated), showing only the features the person chose. Keep the native bar so it adapts
  to each device; never hide the names (UX review N14). Profile opens from the avatar at the top
  of Home. Nourlo's menu opens from the animated Nourlo at the top right of each tab.
- **Help:** no tour before real use (UX review N06). One short hello from Nourlo on Home, once;
  one-time tips (TipKit, inline `TipView`) where a feature is first used, one per screen,
  dismissible; "Help with this page" in Nourlo's menu; the whole tour only from
  Profile › Help & legal.
- **Home structure** (UX review N07, N15, N21; `FeatureLayout.homeRows`): the header (date, Today,
  Nourlo, avatar); the calorie card (calories left, rings, Insights, the one primary button Log food
  with the microphone); the **next meal only** (meal type and calories on one small line, the name
  under it, a tap opens it; "See today's plan" opens Meals); **one grocery line** (spent of the
  budget, what's left, "View list" opens Shop; red only when really over, with the word "over");
  then **one optional line**: today's quests when Daily quests is on, else today's workout, else
  Apple Health activity; Today's log last. No other cards. Whatever is first leads: without tracking
  the next meal (with a "View meal" button); without meals too, the groceries card or the training
  card. Quests are off for new people (Profile › Features › Daily quests), show "N days this week",
  never a streak or "Start a streak", and a missed day shows nothing negative.
- **Profile structure** (UX review N18): the person's card, then four headed groups: My goals
  (Goals & targets), Food preferences (Food & diet), App settings (Features, Currency & prices,
  Appearance, Language, Notifications) and Privacy and help (AI & account, Data & iCloud, Help &
  legal). Language is one page: the language picker at the top, then the voice settings (what
  listens, read answers aloud, the offline model and its credits); there is no separate Voice row.
  Long explanations go one level down ("What's synced"), except what online AI sends and who
  receives it, which stays under the AI switch so it is read before AI is turned on.
- **Cards:** one leading edge and one trailing edge per card: icon column, text and controls align
  to the same x. Rows keep icons in one column and chevrons in one column.
- **Onboarding:** one question per screen in `OnboardingScaffold`: back button and a "3 / 11"
  progress line at the top, the question in large rounded type, the answer area, and the primary
  action pinned at the bottom, at least 40 pt above the screen edge. Nothing scrolls.
- **Touch targets:** 44 × 44 pt minimum (`minTapTarget()`), with space between neighbours.
- **Right-to-left:** layouts mirror automatically in Arabic. Animated letter-by-letter text stays
  left-to-right for Latin scripts and is drawn whole for Arabic.

## Elevation & Depth

Depth is soft and sparing: mostly borders and surface colour, small shadows.

| Level (code name) | Shadow | Use |
| --- | --- | --- |
| Low (`Elevation.low`) | black 4 %, blur 3, y 1 | Chips, small controls |
| Card (`Elevation.card`) | black 4 %, blur 3, y 2 | Cards (`premiumCard`) |
| High (`Elevation.high`) | black 10 %, blur 16, y 6 | Floating overlays, banners, toasts |

Cards also carry a 0.5 pt hairline border and a faint grain texture (`GrainyGradient`). Liquid Glass
comes only from system components (the tab bar on iOS 26); custom content never uses blur behind
text.

## Shapes

All corners are continuous (squircle) curves.

| Radius (code name) | Value | Use |
| --- | --- | --- |
| Chip (`Radius.chip`) | 12 pt | Small controls, badges and icon tiles (chips themselves are pills) |
| Tile (`Radius.tile`) | 16 pt | Inner tiles, secondary cards, pictures |
| Card (`Radius.card`) | 20 pt | Main cards, option rows |
| Sheet (`Radius.sheet`) | 28 pt | Sheets and large containers |
| Pill (`Radius.pill`) | fully round | Buttons, segmented controls, search fields, chips |

## Components

| Component | Code | Notes |
| --- | --- | --- |
| Primary button | `primaryButtonLabel()` + `ScalePressStyle` | Accent fill, on-accent Headline label, pill, 52 pt tall, full width. One per screen. Disabled: 45 % opacity. Press: scale 0.97 |
| Dark button | e.g. "I cooked this" | Ink fill, canvas text, pill. For strong secondary actions on light surfaces |
| Card | `premiumCard()` | Surface, 20 pt radius, hairline border, card shadow, 16 pt padding |
| Home section card | `homeSectionCard(_:)` | Card tinted 13 % with the section's colour; icon badge, title, call to action. Only when groceries or training lead Home |
| Home line | `HomeLine` | One tappable row on a card: 36 pt icon tile, title, one-line detail, trailing action word and chevron; stacks at accessibility sizes |
| Option row | `OnboardingOptionRow` | 44 pt icon tile, title and optional detail, 68 pt minimum height. Selected: an accent outline draws itself around the row; no tick boxes |
| Selection outline | `selectionOutline(_:)` | Shows "chosen" on rows and chips, always together with the tint background (the accent outline alone is only 2.3–2.5:1 on light surfaces, so it never carries the state by itself) |
| Chips | food and diet chips | Pill, wrap with `FlowLayout`; selected uses tint background and the selection outline |
| Flip-board select | `FlapSelect` | Compact picker for one value from a list (language, currency) |
| Ruler | `RulerPicker` | Drag to pick a number (height, weight, budget). Replaces sliders, except the two-thumb price range |
| Nourlo menu | `NourloButton` + `QuickActionsMenu` | The animated Nourlo at top right; tapping makes it hop and solid pills cascade down (no blur behind their text): "Log by voice", "Ask Nourlo" (only while online AI is offered), "Help with this page" and "Profile" (owner, 1 Dec 2026), then "More" with the shortcuts Log food, Shopping list and At home. Only actions for features that are on; never a tab or another pill's destination twice (Profile, also behind the avatar, is the one exception) (UX review N09; `FeatureLayout.quickActionIDs`, `nourloMenuFirst`) |
| Voice review food row | `VoiceCommandSheet.foodRow` | The food's name, then one plain line ("2 × veggie burger · 220 g · 493 kcal", "2 tbsp · about 30 g · …") and "Estimated amount" when the amount is a typical size; a tap (or the chevron, `voice.food.row`) opens the details: other foods it could be, − / + with count and amount boxes, Calories in the same kind of box with a line saying whether it's the estimate or their own figure (never an unexplained underline), and Remove. One food open at a time (UX review N17) |
| Exercise picture | `ExercisePictureView` | RepDB start and finish pictures, clothes tinted with `progress`, on a light tile; credit line underneath |
| Shopping list row | `ShoppingListRow` | A 44 pt bought circle (open: secondary ink; ticked: `progress` fill), the name (body) with why Nourlo added it under it (footnote, sparkles), "2 ×" in secondary ink and the estimated price. Tapping "2 ×" opens a neutral − / + (ink on the grey fill, 44 pt each) and Remove in the row; never an accent stepper on every row. Rows sit in aisle cards; bought food moves to a "Bought" group, struck through, until cleared. Stacks at accessibility sizes |
| At home row | `StockView` rows | Name, amount ("500 g available"), use-by date (red with an icon once past), chevron to its details; grouped Use soon (past or within 3 days) and Everything else, Cook with what I have first, Add food last |
| Sync status | `SyncStatusRow` (Profile › Data & iCloud) | One status at a time under the iCloud switch: Syncing…, "Last synced …", or "Couldn't sync. Your changes are saved on this iPhone." (the reason when known) with one "Try again". No switch where sync can't work (a status line instead); no separate "Sync now" |
| Reminder days | `RemindersView` day circles | The one exception to "no ticks" (UX review N20): a chosen day is filled with the accent **and** carries a small ink tick badge; an open day has a hairline ring, so the two read apart in greyscale. Each day is a full seventh of the row, 44 pt tall; VoiceOver reads the full day name and "Selected" / "Not selected". A reminder that is off hides its time (kept for when it is turned back on); the master "Reminders" control is a standard switch |
| Undo | `UndoToast` | Ink bar at the bottom with what happened (icon + sentence) and Undo, 8 s. Used instead of a confirmation for anything that can be put back: remove, Clear list, Clear bought, bought → At home |
| Lists and settings | system `List(.insetGrouped)` | Profile pages, libraries; rows use the 44 pt minimum height |
| Legal pages | `LegalDocumentView` | Markdown read as title, date, headings, bullets and flowing paragraphs |
| Mascot | `MascotGuideView`, `MascotRig` | Nourlo greets once, helps with the page you're on and reacts. Always optional to interact with |

**Motion vocabulary** (`Theme.swift`): `snappyValue` spring (0.28 s) for values and toggles,
`smoothCard` spring (0.42 s) for cards, `rootSwap` (0.75 s, no bounce) between welcome, onboarding
and the app, `reducedFade` (0.2 s) when Reduce Motion is on. Haptics: selection feedback on choices.

## Do's and Don'ts

**Do**

- Use the named tokens for every colour, spacing, radius and type style.
- Keep one primary (accent) button per screen; everything else is secondary or plain.
- Use the accent for actions and progress only, and pair any colour meaning with a word or icon.
- Use SF Symbols for all icons; give every icon-only control an accessibility label.
- Onboarding never assumes a value the person didn't give: About you's age box starts empty and
  Next waits for an age; one line under Gender says it only changes the calorie estimate and that
  Other uses the midpoint between the male and female formulas (UX review N19)
- Test light and dark, the largest text size, Reduce Motion, and at least one other language
  (German for long words, Arabic for right-to-left).
- Write interface text so it can be translated: no sentences built by gluing strings, no English
  plural endings added in code, and a context key when an English word has two meanings
  ("Back" the muscle vs "Back" the button).
- Credit licensed content where it is shown (RepDB under exercise pictures, Wikibooks under recipes).

**Don't**

- Don't write hex values in views or cache themed colours in a `static let`.
- Don't use the accent for body text or thin lines: Nourlo Pink on the canvas is only 2.3:1.
- Don't use tertiary ink for text under 18 pt.
- Don't put text below 11 pt, or hard-code point sizes that ignore Dynamic Type.
- Don't add custom tab bars, custom back gestures or alerts for things that can be undone.
- Don't show retailer names or use location; there is one catalogue with estimated prices.
- Don't draw, pose or animate exercise figures; exercises use RepDB pictures only.
- Don't use sliders for numbers (use `RulerPicker`) or tick boxes for selection (use the
  selection outline). Exception: reminder days carry a tick badge with their fill, because
  the outline doesn't fit circles that small (see Reminder days above).
- Don't let onboarding screens scroll.
