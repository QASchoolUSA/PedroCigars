# TestFlight checklist

1. Open `Humidor.xcodeproj` in Xcode 16+.
2. Set your Development Team on the Humidor target.
3. Enable **Sign in with Apple** capability (entitlements file is already present).
4. Copy `Humidor/Config/Secrets.example.plist` → `Secrets.plist` and fill Supabase URL + anon key (or keep demo values).
5. Run on a physical device to exercise barcode `DataScanner` (simulator uses demo UPCs).
6. Archive → Distribute App → App Store Connect / TestFlight.
7. Internal testing notes for smokers:
   - Create 2+ humidors
   - Add via barcode demo codes, band photo OCR, search, and manual
   - Confirm match gate never auto-commits without tap
   - Toggle Worth market vs cost basis
   - Opt in to Ranks and verify anonymous display

## Privacy review notes

- Leaderboard defaults **opt-out**
- Camera / photo library / Bluetooth usage strings are in Info.plist
- `ITSAppUsesNonExemptEncryption` is `false`: the app uses HTTPS and an MD5 digest for catalog IDs, with no custom or non-exempt encryption
- No purchase links for Cuban catalog SKUs in US build
