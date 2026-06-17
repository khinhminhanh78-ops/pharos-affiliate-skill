# AffiliateSplitter — Pharos Affiliate/Revenue-Share Skill

`AffiliateSplitter` is an on-chain affiliate and revenue-share settlement contract built for the **Pharos AI Agent Carnival × Anvita Hackathon**. It is packaged as a **Pharos Skill** — a structured capability unit that the Pharos Skill Engine can invoke through natural-language commands. Agents (or users) describe a revenue split in plain language; the Skill Engine translates that intent into `createSplit` / `pay` / `payToken` calls, settling affiliate commissions, referral fees, and co-creator revenue shares directly on-chain with no intermediary custody.

---

## How it works

| Operation | What it does |
|---|---|
| `createSplit(payees[], bps[])` | Registers an immutable N-way split. BPS values must sum to exactly 10 000. Returns a `splitId`. |
| `pay(splitId)` | Accepts native PHRS and immediately pushes each payee's share in the same transaction. Integer-division dust goes to the last payee. |
| `payToken(splitId, token, amount)` | Same mechanics for any ERC-20. Pulls `amount` from the caller via `SafeERC20.safeTransferFrom` and pushes each payee's share directly — the contract never holds a token balance. |
| `earnedNative(payee)` | Cumulative native PHRS received by a payee across all splits. |
| `earnedToken(payee, token)` | Cumulative ERC-20 received by a payee for a specific token. |
| `volumeNative(splitId)` | Total native PHRS routed through a split. |
| `volumeToken(splitId, token)` | Total ERC-20 routed through a split for a specific token. |

---

## Design choices & limitations

**Splits are immutable by design.** Once created, payees and BPS weights cannot be changed. This makes every split trustless — neither the creator nor any admin can redirect funds after the fact. Users who need a different allocation must create a new split.

**Push payments — all payees must be able to receive funds.** `pay` delivers native PHRS by calling each payee address. If any payee is a contract whose `receive` function reverts, the entire `pay` call fails, bricking that split for native payments. This is a deliberate no-custody tradeoff: the contract never holds funds in limbo. Workaround: use `payToken` (ERC-20 `transfer` does not call `receive`), or create a new split that replaces the broken payee address.

**Earnings stats assume standard ERC-20 behaviour.** `volumeToken` and `earnedToken` are derived from the `amount` argument, not from measured balance changes. Fee-on-transfer tokens or rebasing tokens will cause these stats to overstate the amounts actually received by payees. The contract itself holds no token balance, so the reporting inaccuracy is a display issue only — funds do flow correctly to whatever the token contract delivers.

**Max 50 payees per split (gas-DoS guard); every payee must have a non-zero bps.** Splits with more than 50 payees are rejected outright to bound gas costs. Every entry in the `bps` array must be greater than zero — a zero-bps payee is a no-op config that would silently receive nothing.

**Integer-division dust goes to the last payee.** For very small payment amounts, rounding may cause the last payee to receive one or two wei-units more than their exact BPS share. This is predictable and documented; all funds are always fully distributed.

---

## Build & test

```sh
forge build
forge test
```

Requires [Foundry](https://book.getfoundry.sh/). Install with `curl -L https://foundry.paradigm.xyz | bash && foundryup`.

---

## Deploy

See [`references/affiliate-split.md#deploy-verify`](references/affiliate-split.md) for the full deploy and verify workflow. The contract targets the **Pharos Atlantic testnet**.

---

## Skill package

`SKILL.md` is the agent entry point — it defines the natural-language command surface exposed to the Pharos Skill Engine. `references/affiliate-split.md` contains the full command specifications, parameter schemas, and example invocations.
