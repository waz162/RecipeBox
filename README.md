# Recipe Box

A native SwiftUI iOS app for capturing, parsing, and editing recipes. Storage is
local **SwiftData** with automatic **iCloud (CloudKit)** sync; recipe parsing runs
fully **on-device** via Apple **Foundation Models**.

## Features

- **Import from anywhere**
  - **Web links** — reads schema.org `Recipe` JSON-LD instantly when present, otherwise extracts readable page text and structures it with on-device AI.
  - **YouTube** — pulls title, description, and caption transcript.
  - **TikTok** — pulls the caption/description via public oEmbed.
  - **Paste text** — paste any transcript or messy recipe and let the model structure it.
  - **From scratch** — start with a blank, fully-editable recipe.
- **On-device parsing** with Foundation Models `@Generable` guided generation — no network round-trips, no API keys, private by default. Gracefully degrades to a manual editor (prefilled with the raw extracted text) when Apple Intelligence is unavailable.
- **Full editor** — edit every field, plus add / delete / reorder ingredients and steps.
- **Browse** — searchable list (by title, summary, or ingredient), favorites filter, swipe-to-favorite, swipe-to-delete, ingredient checklist, numbered steps, and a link back to the source.
- **iCloud sync** — recipes sync across a user's devices automatically, with a transparent fallback to a local-only store when CloudKit isn't available.

## Requirements

- **Xcode 26+**
- **iOS 26** deployment target (Foundation Models requires iOS 26 + an Apple Intelligence-capable device or simulator)
- A signed-in iCloud account + iCloud capability for sync (optional — the app runs local-only without it)

## Project layout

```
RecipeBox/
├─ RecipeBox.xcodeproj
└─ RecipeBox/
   ├─ RecipeBoxApp.swift          # App entry, ModelContainer wiring
   ├─ RecipeBox.entitlements      # CloudKit + push entitlements
   ├─ Assets.xcassets             # App icon + accent color
   ├─ Models/                     # SwiftData @Model types + RecipeDraft + persistence
   ├─ Parsing/                    # Foundation Models schema + RecipeParser
   ├─ Extractors/                 # Web / YouTube / TikTok extractors + importer
   └─ Views/                      # List, Detail, Add, Editor
```

## Architecture

```
Add Recipe (URL / paste / scratch)
        │
        ▼
  SourceDetector ─► WebExtractor / YouTubeExtractor / TikTokExtractor
        │                         │
        │                  SourceContent (text [+ prebuilt draft])
        │                         ▼
        │                  RecipeParser (FoundationModels @Generable)
        │                         ▼
        └───────────────►   RecipeDraft  ─►  RecipeEditorView (review/edit)
                                                   ▼
                                       SwiftData @Model + CloudKit sync
                                                   ▼
                                     RecipeListView / RecipeDetailView
```

## Building & running

Open `RecipeBox.xcodeproj` in Xcode and run on an iOS 26 simulator or device.

From the command line (simulator, no signing required):

```bash
xcodebuild -project RecipeBox.xcodeproj -scheme RecipeBox \
  -destination 'platform=iOS Simulator,name=iPhone 17' \
  CODE_SIGNING_ALLOWED=NO build
```

### Running on a physical device / enabling iCloud sync

1. Open the project in Xcode → select the **RecipeBox** target → **Signing & Capabilities**.
2. Choose your **Team**; Xcode will register the bundle id `com.recipebox.app` (change it if needed).
3. Ensure the **iCloud** capability is enabled with **CloudKit** and a container such as `iCloud.com.recipebox.app`.
4. Build & run on a device signed into iCloud.

Foundation Models parsing requires a device/simulator with **Apple Intelligence** enabled. When it isn't available, importing still works: the raw extracted text is dropped into the editor for you to shape by hand.

## Notes / out of scope

- Audio download + speech-to-text for videos lacking captions (relies on captions/description + manual paste).
- A system Share Extension to import directly from the share sheet (a natural Phase 2 addition).
