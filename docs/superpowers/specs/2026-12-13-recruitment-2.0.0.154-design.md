# Recruitment for Stella Sora 2.0.0.154

The installed Steam client lists 78 banners; Astralis previously knew 66.
Fallback pulls omitted the featured card, and banner 1001 had no fallback
because it uses a new pity group. Players should be able to pull the cards
offered on those banners and use them with their existing collection.

## Approaches

- **Refresh the tables and keep featured-first pulls.** This uses the same
  path as existing banners and makes the featured reward easy to verify.
  This is the selected approach.
- Prefer the regular five-star pool. This would make the new featured
  characters harder to verify and would change existing banners too.
- Restore rate-based draws and pity. This changes gameplay independently
  of client compatibility and would need separate balance tests.

## Scope and verification

Use the 2.0.0.154 table records for the missing banner, package, storage,
character, progression, Disc, item and Handbook entries. Keep each package
contiguous. Check shared IDs for changes that affect rewards. Preserve
existing saves and keep the client files and extraction tools local.

Regenerate the checked-in assets with Zig 0.16.0. Check new pulls, including
the featured characters on 10121 and 10161, the Disc banners and storage 6
on 1001. Verify that every pool resolves to grantable cards and that
progression and collection data cover the additions. Run the ReleaseSafe
build and unit tests. Record client verification separately from these checks.

## Import and regression checks

Package keys are positions in the client table. Rebuilding the sequence keeps
the 52 new packages and the 65 expanded packages contiguous. Beginner banner 5
now references its own pools instead of the expanded standard pools. Banner
1001 uses storage 6 and ticket 516.

The client links nine affinity quests to each of Kaede, Leafia, and Firstlight
Noya. These quests appear in the acquisition notification and on every login.
With every Recruitment card and its duplicate rewards, the login response
measured 18,329 bytes including encryption overhead. The game server now reserves
32 KiB and tests that the full response fits when the collection grows.

## Client verification

The Steam client reported `2.0.0.154` at login. A ten-pull on 10121 awarded
Kaede and converted the other nine copies into 540 Soul Keys. Two single pulls
on 20121 awarded Labor of Love and a duplicate used for its first limit break.
The server handled all three requests without fallback or rejection.

After restarting both the game server and the client, the two cards retained
their ordinary upgrades and first tier. Kaede's Ember Barrage upgraded to
level 2 and her Dependable Sister talent activated. Her affinity task list
loaded, but the counters still showed zero after the upgrades.

Quick Tier-Up uses separate requests: 2331 for Trekkers and 3134 for Discs.
The empty acknowledgement made the client display level 0. A fresh login
restored the last saved levels. The client logged no `ParseMessage` or
`illegal request` errors, so verification needs to check the resulting
level and tier as well as the request logs.
