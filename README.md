# Humidor

SwiftUI iOS app for cigar collectors — multi-humidor inventory, barcode/photo/manual add, aggregated market valuations, and an opt-in wealth leaderboard.

## Requirements

- Xcode 16+
- iOS 17+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- Supabase project (Auth, Postgres, Edge Functions)

## Setup

```bash
# Optional: regenerate project after editing project.yml
xcodegen generate

open Humidor.xcodeproj

# Configure secrets (gitignored)
cp Humidor/Config/Secrets.example.plist Humidor/Config/Secrets.plist
# Fill SUPABASE_URL and SUPABASE_ANON_KEY — or keep demo values and tap “Continue in demo mode”
# Xcode Cloud and `Scripts/ensure_secrets_plist.sh` copy the example when Secrets.plist is absent.

# Backend
cd supabase
supabase link --project-ref <your-ref>
supabase db push
supabase functions deploy refresh-prices resolve-barcode leaderboard
```

Build and run from **Xcode** (SwiftUI / SwiftData macros). Demo mode works fully offline with a seeded 50-cigar catalog and market estimates.

Band photo training (Create ML → `CigarBandEmbedding.mlmodel`) is documented in [`ml/README.md`](ml/README.md).

## Architecture

| Layer | Choice |
|-------|--------|
| Client | SwiftUI, iOS 17+, MVVM |
| Local | SwiftData (offline-first) |
| Backend | Supabase Auth + Postgres + Edge Functions (URLSession REST client) |
| ID pipeline | Barcode → Vision OCR + Core ML band match → confirm → alias learning |
| Prices | CigarFinder + RingGauge via `refresh-prices` (cached; seeded offline) |

## Design tokens

Quiet warm graphite chrome; brass as accent only.

Ink `#12110F` · Walnut `#1C1A18` · Smoke `#262421` · Ash `#EFE9DE` · Mist `#AAA398` · Muted `#8A847A` · Brass `#C4A574` · Cedar `#8B5E3C`

## Tabs

Home · Humidor · Pairings · Journal · More, on the bottom tab bar. On iOS 26 that bar uses the system Liquid Glass appearance.

The humidor **+** button adds a cigar by barcode, a photo of the ring, a library photo, catalog search, or manual entry. My bar, the CHC archive, cabinet climate, worth, ranks, data, and account live under More.
