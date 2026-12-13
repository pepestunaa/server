# Quick Tier-Up for client 2.0.0.154

The client sends one request for a Trekker or Disc and expects the final
level, EXP, tier and inventory changes. An empty success displays level 0
until the next login. Both buttons should have the same effect as the
individual upgrades and promotions needed to reach the requested tier.

## Approaches

- **Implement both requests.** Use the client's packet definitions and
  existing progression tables. This is the selected approach because it
  delivers the upgrades while keeping the protocol change small.
- Reject the requests. This avoids the incorrect level display but leaves
  both buttons unavailable.
- Leave the fallback in place. This preserves the existing table refresh
  alone, but continues to report success for an operation that did nothing.

## Scope and checks

Regenerate the bindings for 2331–2333 and 3134–3136 from the installed
client dump. Validate the target, EXP items, tier requirements, materials
and gold before modifying the player. Apply the costs and progression once,
including any skin unlock and mission progress. Use the existing save format.

Test successful multi-tier upgrades and failure without partial changes.
Compare the results with the client preview, then restart the server and
client and check the saved cards.

## Inferring the target

The request contains the card ID and a combined list of EXP items. It has
no target tier. Starting at the saved level and EXP, fill the current cap
with whole items, charge the next tier's materials and repeat while items
remain. At a cap, a promotion can cost no EXP items. A partially funded
last tier must fail the whole request.

Each cap discards surplus EXP. The gold calculation instead rounds once
after summing the EXP actually needed across all the caps. From level 10,
tier 1, Kaede needs 3,332,820 EXP to reach level 80, tier 8. The items
supply 3,335,000 EXP, but the charge is 499,923 gold for levels plus
2,250,000 for advancement.

## Client verification

The `2.0.0.154` Steam client received 2332 for Kaede and 3135 for Labor
of Love. Kaede's advancement unlocked her Gallery entry. A subsequent
ordinary upgrade took her from level 80 to 90 and cost another 223,559
gold. The combined deduction matched both operations.

Labor of Love started at level 15, tier 1 with 60 EXP. The preview and
the saved inventory agreed on 3,766,635 gold, 143/3/3/14 EXP items in
descending order of value, and 132/418/105 promotion materials. The
client displayed level 80, tier 8 and the first limit break was retained.

After restarting both servers and the client, the detail screens still
showed Kaede at level 90 and Labor of Love at level 80, both at tier 8.
The saved inventory and gold matched the post-upgrade balances.
