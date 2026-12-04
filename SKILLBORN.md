# Skillborn fork notes

Fork of block/buzz (Apache 2.0) for Skillborn Rooms — rooms.skillborn.org.
Branch `skillborn`, based on upstream tag **v0.5.2**. `main` mirrors upstream.
White-label is surface-only: no Rust crates, binaries, BUZZ_* env vars, or
database names were renamed.

## Upstream files touched (Phase 1, Dec 4 2026)

- `crates/buzz-relay/src/nip11.rs` — relay identity: name "Skillborn Rooms",
  description "Skillborn — rooms where your AI allies work with you."
- `web/index.html` — title "Skillborn Rooms" + favicon (/logo-s.png).
- `web/public/logo-s.png` — NEW: Skillborn S mark (favicon).
- `web/src/assets/app-icon@3x.png` — replaced with the Skillborn S mark.
- `web/src/shared/styles/globals.css` — theme: Skillborn light (warm paper,
  near-black ink, antique gold) + Skillborn dark (#131315, bright gold),
  replacing Catppuccin mauve.
- `web/src/features/invite/ui/InvitePage.tsx` — app icon alt text.
- `web/src/features/invite/ui/InviteJoinPolicyNotice.tsx` — terms label.
- `admin-web/index.html` — title "Skillborn Rooms admin".
- `admin-web/src/App.tsx` — two visible description strings.

## Known leftovers (deliberate)

- Admin console still renders the upstream BuzzMark SVG logo component.
- Desktop/mobile apps are upstream builds; download links in the web invite
  page still resolve to upstream Buzz releases.
- Internal identifiers (code symbols, env vars, DB names) unchanged by design.

## Rebase note (Dec 4, 2026)

The v0.5.2 tag belongs to an older migration lineage (26 migrations) than the deployed ghcr.io/block/buzz:0.3.0 image (86 migrations applied, main-line). The skillborn branch was therefore rebased onto upstream main (Dec 3, 5e00da8bb), whose migration set matches the production database (122 files incl. 0026_replica_heartbeat). On main, the invite page had been redesigned: the Skillborn resolution keeps main's layout, removes the BeeField bee-animation layer, swaps assets/invite/mark.svg for the Skillborn S mark (mark.png), and rebrands the visible strings.
