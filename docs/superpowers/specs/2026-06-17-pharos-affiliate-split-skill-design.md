# Pharos Affiliate Split Skill — Design

**Date:** 2026-06-17
**Target:** Pharos "AI Agent Carnival" (Pharos × Anvita Skill-to-Agent hackathon)
**Status:** Approved (design), pending implementation plan

## 1. Goal

Ship a single, self-contained **Pharos Skill** (per Pharos Skill Engine v0.1.0) that lets an
AI agent run **on-chain affiliate / revenue-share settlement** in natural language.

A creator/KOL registers a payout config once (N payees + basis points). Anyone then pays
into that config (native PHRS or ERC-20); the contract splits the payment **on the spot,
directly to each payee** (no custody), emits per-payee events, and tracks lifetime
earnings on-chain so the agent can answer "how much has X earned".

This is the **on-chain settlement layer** for exactly the crypto-BD/affiliate partnerships
the author's `6degree` product chases — `affiliateScore`, but trustless and on-chain.

## 2. Why this fits the hackathon

A Pharos "Skill" is **not** an SDK/API/contract framework. It is a packaged folder an AI
agent reads to drive Foundry (`cast`/`forge`) against Pharos. A valid skill = (1) a Solidity
contract deployed + **verified** on Atlantic testnet, (2) `SKILL.md` with a Capability Index
mapping natural-language intents to capabilities, (3) `references/<skill>.md` with exact
command templates, (4) assets. Judging rewards **novelty + real on-chain integration +
an agent actually driving it in natural language**. The official example is a Piggy Bank
(time-locked savings); this is more interesting and equally self-contained.

## 3. Contract — `src/AffiliateSplitter.sol`

Solidity ^0.8.20, OpenZeppelin `ReentrancyGuard` + `IERC20`.

### State
```solidity
struct Split { address owner; address[] payees; uint16[] bps; bool exists; }
mapping(uint256 => Split) internal splits;
uint256 public nextSplitId;                                  // first id = 1

// Affiliate earnings tracking (the added highlight)
mapping(uint256 => uint256) public volumeNative;             // total native paid via a split
mapping(address => uint256) public earnedNative;             // lifetime native a payee earned (all splits)
mapping(address => mapping(address => uint256)) public earnedToken; // payee => token => lifetime amount
mapping(uint256 => mapping(address => uint256)) public volumeToken; // split => token => total volume
```

### Functions
```solidity
createSplit(address[] payees, uint16[] bps) returns (uint256 splitId)
pay(uint256 splitId) payable                                 // native PHRS, nonReentrant
payToken(uint256 splitId, address token, uint256 amount)     // ERC-20, nonReentrant
getSplit(uint256 splitId) view returns (address owner, address[] payees, uint16[] bps)
// public mappings above auto-generate getters for earnings/volume queries
```

### Rules / invariants
- `createSplit`: `payees.length == bps.length`, non-empty, no zero address, `sum(bps) == 10000`.
- Splits are **immutable** after creation. No admin/owner mutation function — this is the
  trustless selling point. (Explicitly NOT adding `updateSplit`.)
- `pay`: forwards `msg.value` by bps via low-level `call`; **integer-division dust goes to the
  last payee** (documented). Increments `volumeNative` / `earnedNative`.
- `payToken`: pulls via `transferFrom(payer -> each payee)` directly — contract never custodies
  funds (avoids reentrancy on held balances + stuck funds). Requires prior `approve`.
  Dust to last payee. Increments `volumeToken` / `earnedToken`.

### Events (per-payee granularity so the agent can show the split breakdown via `cast logs`)
```solidity
event SplitCreated(uint256 indexed splitId, address indexed owner, address[] payees, uint16[] bps);
event PaymentReceived(uint256 indexed splitId, address indexed payer, address indexed token, uint256 total); // token = address(0) for native
event Payout(uint256 indexed splitId, address indexed payee, address token, uint256 amount);
```

### Human-readable reverts (must match the reference error table verbatim)
`"Length mismatch"`, `"No payees"`, `"Zero payee"`, `"BPS must total 10000"`,
`"Split not found"`, `"Zero amount"`, `"Transfer failed"`.

## 4. Skill package layout (Pharos Skill Engine conventions)
```
pharos-affiliate-skill/
  SKILL.md                       # Capability Index rows for our 6 intents
  references/affiliate-split.md  # per-capability: command template, params, output parsing, error table, agent steps
  src/AffiliateSplitter.sol
  assets/affiliate-split/AffiliateSplitter.sol   # required copy
  test/AffiliateSplitter.t.sol
```

### SKILL.md Capability Index (intent → reference anchor), written how users actually speak
| User Need (with synonyms) | Capability | Reference anchor |
|---|---|---|
| "set up a revenue share / build an affiliate split for me + a referrer" | create split | `#create-split` |
| "pay N PHRS to split #id / send payment and split it" | pay native | `#pay-native` |
| "pay N <token> to split #id" | pay ERC-20 | `#pay-token` |
| "show split #id / who gets paid and how much" | read split | `#get-split` |
| "how much has <addr> earned / what's split #id's volume" | earnings query | `#earnings` |
| "show payouts / payment history for split #id" | event log query | `#events` |
| "verify the affiliate contract" | verify | `#verify` |

Each reference section includes: exact `cast`/`forge` command block, parameter table, output
parsing rules, error-handling table (matching the contract reverts), numbered agent
guidelines, and a `sleep 10` indexer delay before verify.

### Key command templates (sketch)
- Deploy: `forge create src/AffiliateSplitter.sol:AffiliateSplitter --rpc-url $RPC --private-key $PRIVATE_KEY`
- Verify: `forge verify-contract <addr> AffiliateSplitter --rpc-url $RPC ...` (after `sleep 10`)
- Create: `cast send <addr> "createSplit(address[],uint16[])" "[0xA,0xB]" "[9000,1000]" --rpc-url $RPC --private-key $PRIVATE_KEY` → parse `splitId` from the `SplitCreated` event in the receipt
- Pay native: `cast send <addr> "pay(uint256)" <splitId> --value <amt>ether --rpc-url $RPC --private-key $PRIVATE_KEY`
- Pay token: `cast send <token> "approve(address,uint256)" <addr> <amt> ...` then `cast send <addr> "payToken(uint256,address,uint256)" <splitId> <token> <amt> ...`
- Read: `cast call <addr> "getSplit(uint256)(address,address[],uint16[])" <splitId> --rpc-url $RPC`
- Earnings: `cast call <addr> "earnedNative(address)(uint256)" <payee> --rpc-url $RPC`
- Events: `cast logs --address <addr> "Payout(uint256,address,address,uint256)" --rpc-url $RPC`

## 5. Demo narrative (natural language → on-chain)
1. "Build an affiliate split: KOL Alice 90%, referrer 10%" → returns `splitId` + explorer link.
2. "Sponsor pays 10 PHRS to split #1" → 9 PHRS to Alice, 1 to referrer; show `Payout` events.
3. "Pay 100 mUSDC to split #1" → same ratios (agent runs `approve` first).
4. "Show split #1 / how much has Alice earned" → `getSplit` + `earnedNative`.

Demo ERC-20: mint a `mUSDC` from the engine's `StandardERC20` template.

## 6. Testing & acceptance (TDD — tests first)
`test/AffiliateSplitter.t.sol` (Foundry) covers:
- createSplit validation: `sum != 10000`, length mismatch, zero address, empty → revert with exact messages.
- `pay` splits native correctly across N payees; **dust to last payee**; updates `volumeNative`/`earnedNative`.
- `payToken` via a `MockERC20`: correct transfers, dust, `earnedToken`/`volumeToken`; reverts without approval.
- events emitted with correct args.
- reverts on bad `splitId` and zero amount.

Acceptance:
- `forge build` clean (no warnings); `forge test` all green.
- Deployed to Atlantic testnet; **verified green badge** on `atlantic.pharosscan.xyz`.
- All capabilities driven end-to-end by an agent in natural language.

## 7. Deliverable location
- Project: `/Users/l/Desktop/Claude/pharos-affiliate-skill`
- Build with **TDD** (write `.t.sol` first, then the contract).

## 8. Open items (not blocking design)
- **Deadline** not found on the public event page — confirm before scoping any further extras.
- Pharos Atlantic RPC URL / chain ID / verifier endpoint to be read from `assets/networks.json`
  (per the engine) during implementation.
